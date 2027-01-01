# frozen_string_literal: true

module Plurimath
  module Math
    # Deterministic host-side compile contract for agents and LLM tool
    # calls (plurimath#839). A host asks a model for LaTeX or AsciiMath
    # source, validates it, and compiles the target markup itself:
    #
    #   Plurimath::Math::Compile.validate("x^2", :asciimath)
    #   Plurimath::Math::Compile.normalize("\\dfrac{1}{2}", :latex)
    #   Plurimath::Math::Compile.compile("\\frac{a}{b}", from: :latex,
    #                                                    to: :mathml)
    #
    # Every call returns a Result and never raises a raw Plurimath
    # exception for malformed input, unknown notations, invalid options or
    # bound violations. The contract, its options, diagnostics and tool
    # schema are specified in docs/llm-contract.adoc.
    module Compile
      autoload :Diagnostic, "#{__dir__}/compile/diagnostic"
      autoload :Operation, "#{__dir__}/compile/operation"
      autoload :Options, "#{__dir__}/compile/options"
      autoload :Result, "#{__dir__}/compile/result"
      autoload :TreeLimits, "#{__dir__}/compile/tree_limits"

      SCHEMA = "plurimath.compile/1"

      DEFAULT_MAX_BYTES = 65_536
      DEFAULT_MAX_DEPTH = 64
      DEFAULT_MAX_NODES = 4096

      # Input notation names, in Math::VALID_TYPES order. pma is input-only;
      # metamath is a statement-level notation, so it is accepted as input but
      # not offered as a general compile target.
      INPUT_NOTATIONS = VALID_TYPES.keys.map { |key| key.to_s.freeze }.freeze
      OUTPUT_NOTATIONS = (VALID_TYPES.keys - INPUT_ONLY_TYPES - %i[metamath])
        .map { |key| key.to_s.freeze }.freeze

      # Stable diagnostic codes of the contract. invalid_request is raised
      # only by CompilationRequest for a malformed request envelope.
      ERROR_CODES = %w[
        invalid_request
        invalid_input
        invalid_notation
        unsupported_output_notation
        invalid_option
        unsupported_option
        input_too_large
        depth_exceeded
        node_limit_exceeded
        empty_input
        parse_error
        missing_dependency
        unsupported_output
        write_error
        internal_error
      ].freeze

      # Internal: a validation failure travelling to the operation boundary.
      # Operation#call turns it into a Result error; it never leaves Compile.
      class Refusal < Plurimath::Error
        attr_reader :diagnostic

        def initialize(diagnostic)
          @diagnostic = diagnostic
          super(diagnostic.message)
        end
      end
      private_constant :Refusal

      module_function

      # Validate +text+ in +notation+ without converting it. Returns a
      # Result: ok with tree statistics, or a structured Diagnostic carrying
      # the ParseError offsets and category when the notation refuses it.
      def validate(text, notation, options: {}, **keywords)
        Operation.new(:validate,
                      options: merge_options(options, keywords),
                      notation: notation).call(text)
      end

      # Parse +text+ in +notation+ and emit canonical bytes. The canonical
      # output is the notation's writer (to_asciimath, to_latex, to_mathml,
      # to_omml, to_unicodemath, to_html, to_openmath, to_content_mathml,
      # unitsml as MathML with UnitsML XML). pma is input-only, so its
      # canonical form is its parent notation, AsciiMath.
      def normalize(text, notation, options: {}, **keywords)
        Operation.new(:normalize,
                      options: merge_options(options, keywords),
                      notation: notation).call(text)
      end

      # Parse +text+ as +from+ and compile the target bytes in +to+.
      # +options+ is a closed hash; see docs/llm-contract.adoc.
      def compile(text, from:, to:, options: {}, **keywords)
        Operation.new(:compile,
                      options: merge_options(options, keywords),
                      from: from, to: to).call(text)
      end

      def merge_options(options, keywords)
        return options if keywords.empty?
        return options unless options.is_a?(Hash)

        options.merge(keywords)
      end
      private_class_method :merge_options
    end
  end
end
