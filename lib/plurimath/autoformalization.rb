# frozen_string_literal: true

module Plurimath
  # Deterministic notation normalization and syntactic semantic-alignment
  # checks for LLM autoformalization pipelines (plurimath#849). This layer
  # is a notation-normalization and structural-checking tool, not a prover:
  #
  #   Plurimath::Autoformalization.normalize("\\forall x \\in \\mathbb{R}, x^2 \\ge 0", :latex)
  #   Plurimath::Autoformalization.parse_lean("theorem sq (x : ℝ) : x ^ 2 ≥ 0 := by sorry")
  #   Plurimath::Autoformalization.align("\\forall x \\in \\mathbb{R}, x^2 \\ge 0",
  #                                      "theorem sq (x : ℝ) : x ^ 2 ≥ 0 := by sorry",
  #                                      notation: :latex)
  #   Plurimath::Autoformalization.request(json) # canonical JSON wire
  #
  # The contract, limits and failure taxonomy are specified in
  # docs/autoformalization.adoc.
  module Autoformalization
    autoload :Alignment, "plurimath/autoformalization/alignment"
    autoload :AlignmentReport, "plurimath/autoformalization/alignment_report"
    autoload :Check, "plurimath/autoformalization/check"
    autoload :Diagnostic, "plurimath/autoformalization/diagnostic"
    autoload :Difference, "plurimath/autoformalization/difference"
    autoload :LeanParseResult, "plurimath/autoformalization/lean_parse_result"
    autoload :LeanParser, "plurimath/autoformalization/lean_parser"
    autoload :LeanStatement, "plurimath/autoformalization/lean_statement"
    autoload :ModelStats, "plurimath/autoformalization/model_stats"
    autoload :NormalForm, "plurimath/autoformalization/normal_form"
    autoload :Normalizer, "plurimath/autoformalization/normalizer"
    autoload :Request, "plurimath/autoformalization/request"
    autoload :StatementShape, "plurimath/autoformalization/statement_shape"
    autoload :TokenNormalizer, "plurimath/autoformalization/token_normalizer"

    # Wire schema version shared by every request, response and report.
    SCHEMA = "plurimath.autoformalization/1"

    # Output notations a normal form produces by default.
    DEFAULT_TARGETS = %w[asciimath latex mathml].freeze

    module_function

    # Parse +text+ in +notation+ and write the canonical targets (default
    # AsciiMath, LaTeX and MathML). Never raises for malformed input; returns
    # a NormalForm carrying the model, the canonical outputs and structured
    # diagnostics.
    def normalize(text, notation, targets: DEFAULT_TARGETS)
      Normalizer.normalize(text, notation, targets: targets)
    end

    # Parse a Lean 4 declaration or bare proposition in the supported
    # statement subset. Returns a LeanParseResult; never raises for malformed
    # input.
    def parse_lean(text)
      LeanParser.parse(text)
    end

    # Align an informal statement (+informal_text+ in +notation+) with a
    # formal Lean statement string. Returns an AlignmentReport with a
    # deterministic :aligned, :misaligned, :unparseable or :unsupported
    # status, its checks, differences and diagnostics.
    def align(informal_text, lean_text, notation: :latex,
              targets: DEFAULT_TARGETS)
      Alignment.new(notation: notation, targets: targets)
        .call(informal_text, lean_text)
    end

    # Run one JSON request document (docs/autoformalization.schema.json) and
    # return the canonical JSON response String. Never raises for malformed
    # requests.
    def request(json)
      Request.call(json)
    end

    # The notations normalize can write as targets.
    def writable_notations
      (Math::VALID_TYPES.keys - Math::INPUT_ONLY_TYPES).map(&:to_s).freeze
    end

    # The notations normalize accepts as input.
    def input_notations
      Math::VALID_TYPES.keys.map(&:to_s).freeze
    end
  end
end
