# frozen_string_literal: true

require "json"

module Plurimath
  # Pandoc JSON-AST filter used by the `plurimath-pandoc` executable.
  #
  # It converts every `Math` node in a Pandoc JSON document from one
  # Plurimath notation to another:
  #
  #   pandoc input.md --filter plurimath-pandoc --to html
  #   PLURIMATH_FROM=asciimath PLURIMATH_TO=mathml pandoc input.md --to html
  #
  # The document is read from the positional file argument Pandoc passes to
  # JSON filters or, absent one, from stdin; the transformed JSON is written
  # to stdout. Every other node and field of the document is preserved.
  module PandocFilter
    DEFAULT_FROM = "latex"
    DEFAULT_TO = "mathml"
    DEFAULT_EMIT = "auto"
    EMIT_MODES = %w[auto raw math].freeze

    # Notation aliases accepted on the command line and in the environment.
    INPUT_ALIASES = {
      "tex" => "latex",
      "unicodemath" => "unicode",
      "umath" => "unicode",
      "mathml3" => "mathml",
    }.freeze

    OUTPUT_ALIASES = {
      "tex" => "latex",
      "unicodemath" => "unicode",
      "umath" => "unicode",
    }.freeze

    # Pandoc raw-node format used by --emit raw (and by the default for these
    # targets). MathML and HTML go into HTML/EPUB output; OMML is Word's
    # Open XML math markup for docx output.
    RAW_FORMATS = {
      "mathml" => "html",
      "html" => "html",
      "omml" => "openxml",
    }.freeze

    USAGE = <<~USAGE
      Usage: plurimath-pandoc [options] [FILE]

      Converts every Math node in a Pandoc JSON document between Plurimath
      notations. Reads FILE when given, otherwise stdin; writes JSON to stdout.

      Options:
        -f, --from NOTATION   Input notation (default: $PLURIMATH_FROM or latex)
        -t, --to NOTATION     Output notation (default: $PLURIMATH_TO or mathml)
            --emit MODE       auto (default), raw, or math
            --strict          Exit 1 on the first formula that fails to convert
        -h, --help            Show this help

      Notations:
        input:  asciimath content_mathml html latex mathml omml openmath
                unicode unitsml pma
        output: asciimath content_mathml html latex mathml omml openmath
                unicode unitsml

      --emit controls how a converted Math node is written back:
        auto   RawInline/RawBlock for mathml (format html) and omml (format
               openxml), so HTML and docx writers emit the markup verbatim;
               any other target replaces the Math node text in place
        raw    always write RawInline/RawBlock
        math   always keep the Math node and replace its text

      A formula that fails to convert is left unchanged and reported on
      stderr; --strict exits 1 instead.

      Environment: PLURIMATH_FROM, PLURIMATH_TO, PLURIMATH_EMIT.
    USAGE

    # Raised for argument errors and, under --strict, conversion failures.
    class Error < StandardError
    end

    class << self
      # Entry point for `plurimath-pandoc`. Returns the process exit status.
      def run(argv, input: $stdin, output: $stdout, error: $stderr)
        options = parse_options(argv)
        if options[:help]
          output.puts(USAGE)
          return 0
        end

        document = JSON.parse(read_json(options[:path], input))
        context = { converted: 0, failed: 0, error: error }
        transformed = transform_document(document, options, context)
        output.puts(JSON.generate(transformed))
        0
      rescue Error, JSON::ParserError, SystemCallError => e
        error.puts("plurimath-pandoc: #{e.message}")
        1
      end

      # Returns a copy of a parsed Pandoc JSON document with every Math node
      # converted according to +options+
      # (+:from+, +:to+, +:emit+, +:strict+). The input document is not
      # mutated.
      def transform_document(document, options, context = default_context)
        transform_value(document, options, context)
      end

      private

      def default_context
        { converted: 0, failed: 0, error: $stderr }
      end

      def transform_value(value, options, context)
        case value
        when Array
          value.map { |item| transform_value(item, options, context) }
        when Hash
          if math_node?(value)
            convert_math_node(value, options, context)
          else
            transform_hash(value, options, context)
          end
        else
          value
        end
      end

      def transform_hash(hash, options, context)
        hash.each_with_object({}) do |(key, item), result|
          result[key] = transform_value(item, options, context)
        end
      end

      # A Pandoc Math node is {"t"=>"Math", "c"=>[MathType, source]} where
      # MathType is {"t"=>"InlineMath"} or {"t"=>"DisplayMath"}.
      def math_node?(value)
        value["t"] == "Math" &&
          value["c"].is_a?(Array) &&
          value["c"].size == 2 &&
          value["c"][0].is_a?(Hash) &&
          value["c"][1].is_a?(String)
      end

      def convert_math_node(node, options, context)
        math_type, source = node["c"]
        display = math_type["t"] == "DisplayMath"
        return node if source.strip.empty?

        converted = convert_source(source, options, context, display: display)
        return node if converted.nil?

        context[:converted] += 1
        if raw_emit?(options)
          wrapper = display ? "RawBlock" : "RawInline"
          { "t" => wrapper, "c" => [raw_format(options[:to]), converted] }
        else
          { "t" => "Math", "c" => [math_type, converted] }
        end
      end

      def convert_source(source, options, context, display:)
        convert_formula(source, options[:from], options[:to], display: display)
      rescue StandardError => e
        context[:failed] += 1
        message = "cannot convert Math node (#{options[:from]} to #{options[:to]}): " \
                  "#{e.message}"
        raise Error, message if options[:strict]

        context[:error].puts("plurimath-pandoc: warning: #{message}")
        nil
      end

      def convert_formula(source, from, to, display:)
        formula = Plurimath::Math.parse(source, from)
        case to
        when "mathml"
          xml = formula.to_mathml(display_style: display)
          display ? xml : inline_mathml(xml)
        when "omml" then formula.to_omml(display_style: display)
        when "asciimath" then formula.to_asciimath
        when "html" then formula.to_html
        when "latex" then formula.to_latex
        when "openmath" then formula.to_openmath
        when "content_mathml" then formula.to_content_mathml
        when "unicode" then formula.to_unicodemath
        when "unitsml" then formula.to_mathml(unitsml: { xml: true })
        else
          raise Error, "unsupported output notation: #{to}"
        end
      end

      # Plurimath's MathML writer emits display="block" on <math> for every
      # formula. Pandoc distinguishes InlineMath from DisplayMath, so inline
      # math rewrites the root attribute to display="inline".
      def inline_mathml(xml)
        xml.sub(/(<math\b[^>]*?)\sdisplay="block"/m, '\1 display="inline"')
      end

      def raw_emit?(options)
        case options[:emit]
        when "raw" then true
        when "math" then false
        else RAW_FORMATS.key?(options[:to])
        end
      end

      def raw_format(to)
        RAW_FORMATS.fetch(to, to)
      end

      def parse_options(argv)
        raw = { strict: false, help: false }
        args = argv.dup
        until args.empty?
          arg = args.shift
          case arg
          when "-h", "--help" then raw[:help] = true
          when "--strict" then raw[:strict] = true
          when "-f", "--from" then raw[:from] = option_value(args, arg)
          when "-t", "--to" then raw[:to] = option_value(args, arg)
          when "--emit" then raw[:emit] = option_value(args, arg)
          when /\A--from=(.+)\z/ then raw[:from] = Regexp.last_match(1)
          when /\A--to=(.+)\z/ then raw[:to] = Regexp.last_match(1)
          when /\A--emit=(.+)\z/ then raw[:emit] = Regexp.last_match(1)
          when /\A-/ then raise Error, "unknown option: #{arg}"
          else raw[:path] = positional_path(raw, arg)
          end
        end
        raw[:help] ? raw : build_options(raw)
      end

      def option_value(args, option)
        value = args.shift
        raise Error, "missing value for #{option}" if value.nil? || value.empty?

        value
      end

      def positional_path(raw, arg)
        raise Error, "unexpected argument: #{arg}" if raw[:path]

        arg
      end

      def build_options(raw)
        from = normalize_type(raw[:from] || env_value("PLURIMATH_FROM") || DEFAULT_FROM,
                              INPUT_ALIASES)
        to = normalize_type(raw[:to] || env_value("PLURIMATH_TO") || DEFAULT_TO,
                            OUTPUT_ALIASES)
        emit = (raw[:emit] || env_value("PLURIMATH_EMIT") || DEFAULT_EMIT).downcase
        validate_types!(from, to)
        validate_emit!(emit)
        raw.merge(from: from, to: to, emit: emit)
      end

      def env_value(name)
        value = ENV.fetch(name, nil)
        value.nil? || value.empty? ? nil : value
      end

      def normalize_type(value, aliases)
        name = value.to_s.strip.downcase
        aliases.fetch(name, name)
      end

      def validate_types!(from, to)
        unless input_types.include?(from)
          raise Error, "unknown input notation #{from.inspect} " \
                       "(supported: #{input_types.sort.join(', ')})"
        end
        return if output_types.include?(to)

        raise Error, "unknown output notation #{to.inspect} " \
                     "(supported: #{output_types.sort.join(', ')})"
      end

      def validate_emit!(emit)
        return if EMIT_MODES.include?(emit)

        raise Error, "unknown --emit mode #{emit.inspect} " \
                     "(supported: #{EMIT_MODES.join(', ')})"
      end

      def input_types
        Plurimath::Math::VALID_TYPES.keys.map(&:to_s)
      end

      def output_types
        (Plurimath::Math::VALID_TYPES.keys - Plurimath::Math::INPUT_ONLY_TYPES).map(&:to_s)
      end

      def read_json(path, input)
        path ? File.read(path) : input.read
      end
    end
  end
end
