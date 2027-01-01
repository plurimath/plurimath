# frozen_string_literal: true

module Plurimath
  module Math
    module Compile
      # Runs one validate, normalize or compile call. Every refusal inside
      # becomes a structured Diagnostic, so the public contract never
      # raises a raw Plurimath exception for input it was asked to judge.
      class Operation
        MATHML_WRITE_KEYS = %i[
          display_style split_on_linebreak intent unary_function_spacing
          legacy_mstyle profile context
        ].freeze
        OMML_WRITE_KEYS = %i[
          display_style split_on_linebreak profile context
        ].freeze
        private_constant :MATHML_WRITE_KEYS, :OMML_WRITE_KEYS

        def initialize(operation, options: {}, notation: nil, from: nil,
                       to: nil)
          @operation = operation
          @raw_options = options
          @notation = notation
          @from = from
          @to = to
          @result_notation = nil
        end

        def call(text)
          source, target = resolve_notations
          plan = Options.resolve(
            @raw_options,
            operation: @operation,
            from: source,
            to: target,
          )
          run(text, source, target, plan)
        rescue Refusal => e
          failure(e.diagnostic)
        rescue SystemStackError => e
          failure(exception_diagnostic("depth_exceeded",
                                       "input exceeded the recursion limit", e))
        rescue StandardError => e
          failure(exception_diagnostic(
                    "internal_error",
                    "internal error: #{e.class}: #{e.message}",
                    e,
                  ))
        end

        private

        def resolve_notations
          case @operation
          when :compile then compile_notations
          when :validate then validate_notations
          when :normalize then normalize_notations
          end
        end

        def compile_notations
          source = input_notation!(@from)
          target = input_notation!(@to)
          @result_notation = target.to_s
          ensure_output_notation!(target)
          [source, target]
        end

        def validate_notations
          source = input_notation!(@notation)
          @result_notation = source.to_s
          [source, nil]
        end

        def normalize_notations
          source = input_notation!(@notation)
          target = Options.canonical_notation(source)
          @result_notation = target.to_s
          [source, target]
        end

        def input_notation!(value)
          return value.to_sym if Math.valid_type?(value)

          refuse("invalid_notation",
                 "unknown notation #{value.inspect}; valid notations: " \
                 "#{INPUT_NOTATIONS.join(', ')}")
        end

        def ensure_output_notation!(notation)
          return if OUTPUT_NOTATIONS.include?(notation.to_s)

          refuse("unsupported_output_notation",
                 "notation #{notation} has no writer; writable notations: " \
                 "#{OUTPUT_NOTATIONS.join(', ')}")
        end

        def run(text, source, target, plan)
          check_text!(text, plan)
          formula = parse!(text, source, plan)
          nodes, depth = TreeLimits.measure(formula)
          check_limits!(nodes, depth, plan)
          stats = { "bytes" => text.bytesize, "nodes" => nodes, "depth" => depth }
          if @operation == :validate
            return Result.new(operation: @operation, notation: @result_notation,
                              stats: stats)
          end

          output = empty_model?(nodes) ? "" : write!(formula, target, plan)
          Result.new(operation: @operation, notation: @result_notation,
                     output: output, stats: stats)
        end

        def check_text!(text, plan)
          unless text.is_a?(String) && text.valid_encoding?
            refuse("invalid_input",
                   "input must be a String with valid encoding")
          end
          unless text.encoding.ascii_compatible?
            refuse("invalid_input",
                   "input encoding must be UTF-8 or ASCII-compatible")
          end
          if text.bytesize > plan[:max_bytes]
            refuse("input_too_large",
                   "input is #{text.bytesize} bytes, exceeding " \
                   "max_bytes #{plan[:max_bytes]}")
          end
          return unless plan[:strict] && text.strip.empty?

          refuse("empty_input", "input is blank")
        end

        def parse!(text, source, plan)
          with_contract_locale(source, plan[:parse]) do |options|
            Math.parse(text, source, **options)
          end
        rescue MissingDependencyError => e
          refuse_exception("missing_dependency", e)
        rescue Errors::UnsupportedLocale, ParseOptionError,
               InvalidTypeError => e
          refuse_exception(option_error_code(e), e)
        rescue ParseError => e
          refuse_parse_error(e)
        rescue SystemStackError => e
          refuse_exception("depth_exceeded", e,
                           message: "input nesting exceeded the parser stack limit")
        end

        # The contract reads no ambient configuration: a localized notation
        # parses with the default locale unless the locale option names one.
        def with_contract_locale(source, options)
          return yield(options) if options.key?(:locale)
          return yield(options) unless LOCALIZED_PARSE_TYPES.include?(source)
          return yield(options) if Plurimath.configuration.locale.nil?

          Plurimath.with_configuration do |config|
            config.locale = nil
            yield(options)
          end
        end

        def option_error_code(error)
          case error
          when Errors::UnsupportedLocale then "invalid_option"
          when InvalidTypeError then "invalid_notation"
          else "unsupported_option"
          end
        end

        def check_limits!(nodes, depth, plan)
          if depth > plan[:max_depth]
            refuse("depth_exceeded",
                   "formula depth #{depth} exceeds max_depth #{plan[:max_depth]}")
          end
          if nodes > plan[:max_nodes]
            refuse("node_limit_exceeded",
                   "formula has #{nodes} nodes, exceeding " \
                   "max_nodes #{plan[:max_nodes]}")
          end
          return unless plan[:strict] && empty_model?(nodes)

          refuse("empty_input", "input produced a formula with no nodes")
        end

        # The root Formula alone counts one node; a formula with no content
        # nodes is empty (an empty AsciiMath parse holds only a slice leaf).
        def empty_model?(nodes)
          nodes <= 1
        end

        def write!(formula, target, plan)
          write_output(formula, target, plan[:write])
        rescue Openmath::UnsupportedError, Errors::UnsupportedSerialization => e
          refuse_exception("unsupported_output", e)
        rescue MissingDependencyError => e
          refuse_exception("missing_dependency", e)
        rescue ParseError => e
          refuse_write_error(target, e)
        rescue ArgumentError => e
          refuse_exception("invalid_option", e)
        rescue SystemStackError => e
          refuse_exception(
            "depth_exceeded", e,
            message: "target writer recursion exceeded the stack limit"
          )
        rescue StandardError => e
          refuse_exception("write_error", e)
        end

        def refuse_write_error(target, error)
          detail = error.cause ? error.cause.message : error.message
          refuse("write_error",
                 "cannot write #{target} output: #{detail.to_s.strip}",
                 cause: error.cause || error)
        end

        def write_output(formula, target, options)
          case target
          when :asciimath then formula.to_asciimath
          when :latex then formula.to_latex
          when :unicode then formula.to_unicodemath
          when :html then formula.to_html
          when :mathml then formula.to_mathml(**mathml_options(options))
          when :omml then formula.to_omml(**omml_options(options))
          when :unitsml then formula.to_mathml(unitsml: { xml: true })
          when :openmath
            formula.to_openmath(version: options.fetch(:version, 2))
          when :content_mathml
            formula.to_content_mathml(version: options.fetch(:version, 2))
          when :typst then formula.to_typst
          when :lean then formula.to_lean
          when :metamath then formula.to_metamath
          end
        end

        def mathml_options(options)
          MATHML_WRITE_KEYS.each_with_object({}) do |key, args|
            args[key] = options[key] if options.key?(key)
          end
        end

        def omml_options(options)
          OMML_WRITE_KEYS.each_with_object({}) do |key, args|
            args[key] = options[key] if options.key?(key)
          end
        end

        def refuse_parse_error(error)
          detail = (error.cause&.message || error.message).to_s.strip
          refuse("parse_error", detail,
                 byte_offset: error.byte_offset, char_offset: error.char_offset,
                 category: error.category, cause: error.cause || error)
        end

        def refuse_exception(code, error, message: nil)
          refuse(code, (message || error.message).to_s.strip,
                 cause: error.cause || error)
        end

        def exception_diagnostic(code, message, error)
          Diagnostic.new(code: code, message: message,
                         cause: error.cause || error)
        end

        def refuse(code, message, **fields)
          diagnostic = Diagnostic.new(code: code, message: message, **fields)
          raise Refusal.new(diagnostic)
        end

        def failure(diagnostic)
          Result.new(operation: @operation, notation: @result_notation,
                     error: diagnostic)
        end
      end
    end
  end
end
