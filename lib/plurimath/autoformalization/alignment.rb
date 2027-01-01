# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # Runs the SA-PASS-style syntactic alignment of one informal statement
    # and one formal Lean statement and returns an AlignmentReport.
    #
    # This is a structural check, not a prover: it normalizes the informal
    # statement through Plurimath's parser and canonical writers, parses the
    # Lean statement's header and common tokens, and compares binders,
    # connective structure, operands, operators, normalized claims and the
    # forward/backward shadow directions (Lean ⇒ informal and informal ⇒
    # Lean as multiset containment of assumptions and claims). It makes no
    # claim about mathematical truth or provability.
    class Alignment
      CHECK_NAMES = %w[
        informal_normalization
        lean_parse
        binder_alignment
        connective_structure
        operand_alignment
        operator_alignment
        normal_form_comparison
        forward_shadow
        backward_shadow
      ].freeze
      STRUCTURAL_CHECK_NAMES = CHECK_NAMES.drop(2).freeze
      UNPARSEABLE_CODES = %w[
        parse_error lean_parse_error invalid_input empty_input
      ].freeze
      UNSUPPORTED_CODES = %w[
        invalid_notation unsupported_target invalid_option lean_unsupported
        unsupported_unit_expression unsupported_informal_statement
        unsupported_output write_error missing_dependency depth_exceeded
        internal_error
      ].freeze
      NUMERIC_OPERATORS =
        (TokenNormalizer::ARITHMETIC_OPS + TokenNormalizer::FUNCTION_OPS).freeze

      attr_reader :notation, :targets

      def initialize(notation: :latex, targets: Autoformalization::DEFAULT_TARGETS)
        @notation = notation
        @targets = targets
      end

      def call(informal_text, lean_text)
        diagnostics = []
        normal_form = Normalizer.normalize(informal_text, @notation,
                                           targets: align_targets)
        diagnostics.concat(normal_form.diagnostics)
        lean_result = LeanParser.parse(lean_text)
        diagnostics.concat(lean_result.diagnostics)

        informal_shape = build_informal_shape(normal_form, diagnostics)
        units = units_informal?(normal_form)
        if units
          diagnostics << Diagnostic.new(
            code: "unsupported_unit_expression",
            message: "informal input is a unit expression, not a proposition; " \
                     "Lean statement alignment is not supported for units",
          )
        end
        lean_shape = lean_result.ok? ? lean_result.statement.structure : nil

        checks = [normalization_check(normal_form), lean_parse_check(lean_result)]
        differences = []
        skip_reason = skip_reason(normal_form: normal_form,
                                  informal_shape: informal_shape,
                                  lean_result: lean_result, units: units)
        if skip_reason
          append_skipped_checks(checks, skip_reason)
        else
          structural_checks(informal_shape, lean_shape, checks, differences)
        end

        AlignmentReport.new(
          status: compute_status(diagnostics, checks),
          checks: checks, differences: differences,
          diagnostics: diagnostics, normal_form: normal_form,
          lean_parse_result: lean_result, notation: @notation.to_s,
          informal_text: informal_text, lean_text: lean_text
        )
      end

      private

      # Alignment always derives its canonical normal form from the AsciiMath
      # writer, so the AsciiMath output is added to the requested targets
      # when it is not already among them.
      def align_targets
        raw = @targets.is_a?(Array) ? @targets : [@targets]
        return @targets if raw.empty?
        return @targets unless raw.all? { |target| target.is_a?(String) || target.is_a?(Symbol) }
        return @targets if raw.map(&:to_s).include?("asciimath")

        raw + ["asciimath"]
      end

      def build_informal_shape(normal_form, diagnostics)
        return nil unless normal_form.ok?

        text = informal_normal_form_text(normal_form, diagnostics)
        return nil if text.nil?

        shape = StatementShape.from_tokens(
          TokenNormalizer.normalize(text, style: :asciimath),
        )
        unless shape.valid?
          diagnostics << Diagnostic.new(
            code: "unsupported_informal_statement",
            message: "informal statement structure is outside the supported " \
                     "subset: #{shape.issues.join(', ')}",
          )
          return nil
        end
        shape
      end

      def informal_normal_form_text(normal_form, diagnostics)
        output = normal_form.outputs["asciimath"]
        return output if output

        normal_form.model.to_asciimath
      rescue StandardError => e
        diagnostics << Diagnostic.new(
          code: "unsupported_informal_statement",
          message: "cannot derive canonical AsciiMath for alignment: " \
                   "#{e.class}: #{e.message}",
          cause: e,
        )
        nil
      end

      def units_informal?(normal_form)
        return false unless normal_form.ok?

        normal_form.notation == "unitsml" ||
          ModelStats.contains?(normal_form.model, Math::Function::Unitsml)
      end

      def skip_reason(normal_form:, informal_shape:, lean_result:, units:)
        return "unsupported_unit_expression" if units
        return "informal_unavailable" unless normal_form.ok?
        return "unsupported_informal_statement" if informal_shape.nil?
        return "lean_unavailable" unless lean_result.ok?

        return "unsupported_lean_statement" unless lean_result.statement.valid_structure?

        nil
      end

      def normalization_check(normal_form)
        if normal_form.ok?
          Check.new(
            name: "informal_normalization", status: :pass,
            details: {
              "notation" => normal_form.notation,
              "normal_form" => normal_form.normal_form,
              "outputs" => normal_form.outputs.keys.sort,
            }
          )
        else
          Check.new(
            name: "informal_normalization", status: :fail,
            details: {
              "diagnostic_codes" => normal_form.diagnostics.map(&:code),
            }
          )
        end
      end

      def lean_parse_check(lean_result)
        if lean_result.ok?
          statement = lean_result.statement
          Check.new(
            name: "lean_parse", status: :pass,
            details: {
              "kind" => statement.kind.to_s,
              "name" => statement.name,
              "binder_count" => statement.binders.length,
              "hypothesis_count" => statement.hypothesis_binders.length,
            }
          )
        elsif lean_result.unsupported?
          Check.new(
            name: "lean_parse", status: :skipped,
            details: {
              "reason" => "lean_unsupported",
              "diagnostic_codes" => lean_result.diagnostics.map(&:code),
            }
          )
        else
          Check.new(
            name: "lean_parse", status: :fail,
            details: {
              "diagnostic_codes" => lean_result.diagnostics.map(&:code),
            }
          )
        end
      end

      def append_skipped_checks(checks, reason)
        STRUCTURAL_CHECK_NAMES.each do |name|
          checks << Check.new(name: name, status: :skipped,
                              details: { "reason" => reason })
        end
      end

      def structural_checks(informal_shape, lean_shape, checks, differences)
        checks << binder_check(informal_shape, lean_shape, differences)
        checks << connective_check(informal_shape, lean_shape, differences)
        checks << operand_check(informal_shape, lean_shape, differences)
        checks << operator_check(informal_shape, lean_shape, differences)
        checks << normal_form_check(informal_shape, lean_shape, differences)
        common = common_connective_structure?(informal_shape, lean_shape)
        checks << shadow_check(:forward_shadow, informal_shape, lean_shape,
                               common, differences)
        checks << shadow_check(:backward_shadow, informal_shape, lean_shape,
                               common, differences)
      end

      def binder_check(informal_shape, lean_shape, differences)
        before = differences.length
        informal = informal_shape.binder_triples
        lean = lean_shape.binder_triples
        details = {
          "informal_binders" => informal.map { |item| format_binder(item) },
          "lean_binders" => lean.map { |item| format_binder(item) },
        }
        if informal.empty? && !lean.empty?
          details["reason"] = "no_informal_binders"
          return Check.new(name: "binder_alignment", status: :skipped,
                           details: details)
        end

        add_multiset_differences(
          informal, lean, differences,
          missing_in_lean: "binder_missing_in_lean",
          missing_in_informal: "binder_missing_in_informal"
        ) { |item| format_binder(item) }
        status = differences.length == before ? :pass : :fail
        Check.new(name: "binder_alignment", status: status, details: details)
      end

      def connective_check(informal_shape, lean_shape, differences)
        before = differences.length
        informal_counts = token_counts(informal_shape.proposition_tokens,
                                       TokenNormalizer::CONNECTIVE_OPS)
        lean_counts = token_counts(lean_shape.proposition_tokens,
                                   TokenNormalizer::CONNECTIVE_OPS)
        quantifier_check(informal_shape, lean_shape, differences)
        count_check(quantifier_or_claim_counts(informal_shape, lean_shape),
                    differences)
        hash_count_differences(
          informal_counts, lean_counts, differences,
          missing_in_lean: "connective_missing_in_lean",
          missing_in_informal: "connective_missing_in_informal"
        )
        details = {
          "quantifier_kinds" => {
            "informal" => informal_shape.quantifier_kinds,
            "lean" => lean_shape.quantifier_kinds,
          },
          "quantifiers_compatible" =>
            quantifier_compatible?(informal_shape, lean_shape),
          "connectives" => sorted_counts(informal_counts, lean_counts),
          "claim_count" => {
            "informal" => informal_shape.claims.length,
            "lean" => lean_shape.claims.length,
          },
          "assumption_count" => {
            "informal" => informal_shape.assumptions.length,
            "lean" => lean_shape.assumptions.length,
          },
          "common_connective_structure" =>
            common_connective_structure?(informal_shape, lean_shape),
        }
        status = differences.length == before ? :pass : :fail
        Check.new(name: "connective_structure", status: status,
                  details: details)
      end

      def quantifier_check(informal_shape, lean_shape, differences)
        return if quantifier_compatible?(informal_shape, lean_shape)

        differences << Difference.new(
          code: "quantifier_mismatch",
          detail: "informal #{format_kinds(informal_shape.quantifier_kinds)}, " \
                  "lean #{format_kinds(lean_shape.quantifier_kinds)}",
        )
      end

      # An informal statement with no explicit binders leaves universal
      # quantification implicit, so it is compatible with Lean's declaration
      # binders (all ∀); an explicit ∃ on the Lean side, or an explicit
      # quantifier on the informal side, must match exactly.
      def quantifier_compatible?(informal_shape, lean_shape)
        return true if informal_shape.quantifier_kinds == lean_shape.quantifier_kinds

        informal_shape.binders.empty? &&
          lean_shape.quantifier_kinds.all?("forall")
      end

      def quantifier_or_claim_counts(informal_shape, lean_shape)
        [
          ["claim_count_mismatch", "claims", informal_shape.claims.length,
           lean_shape.claims.length],
          ["assumption_count_mismatch", "assumptions",
           informal_shape.assumptions.length, lean_shape.assumptions.length],
        ]
      end

      def count_check(pairs, differences)
        pairs.each do |code, label, informal, lean|
          next if informal == lean

          differences << Difference.new(
            code: code,
            detail: "informal #{informal} #{label}, lean #{lean} #{label}",
          )
        end
      end

      def operand_check(informal_shape, lean_shape, differences)
        informal_counts = operand_counts(informal_shape.proposition_tokens)
        lean_counts = operand_counts(lean_shape.proposition_tokens)
        hash_count_differences(
          informal_counts, lean_counts, differences,
          missing_in_lean: "operand_missing_in_lean",
          missing_in_informal: "operand_missing_in_informal"
        )
        status = counts_equal?(informal_counts, lean_counts) ? :pass : :fail
        Check.new(
          name: "operand_alignment", status: status,
          details: {
            "informal" => informal_counts.keys.sort.to_h do |key|
              [key, informal_counts[key]]
            end,
            "lean" => lean_counts.keys.sort.to_h { |key| [key, lean_counts[key]] },
          }
        )
      end

      def operator_check(informal_shape, lean_shape, differences)
        informal_counts = token_counts(informal_shape.proposition_tokens,
                                       NUMERIC_OPERATORS)
        lean_counts = token_counts(lean_shape.proposition_tokens,
                                   NUMERIC_OPERATORS)
        hash_count_differences(
          informal_counts, lean_counts, differences,
          missing_in_lean: "operator_missing_in_lean",
          missing_in_informal: "operator_missing_in_informal"
        )
        status = counts_equal?(informal_counts, lean_counts) ? :pass : :fail
        Check.new(name: "operator_alignment", status: status,
                  details: sorted_counts(informal_counts, lean_counts))
      end

      def normal_form_check(informal_shape, lean_shape, differences)
        claims_equal = informal_shape.claims == lean_shape.claims
        assumptions_equal =
          multiset_difference(informal_shape.assumptions,
                              lean_shape.assumptions).empty? &&
          multiset_difference(lean_shape.assumptions,
                              informal_shape.assumptions).empty?
        claim_differences(informal_shape.claims, lean_shape.claims, differences)
        add_multiset_differences(
          informal_shape.assumptions, lean_shape.assumptions, differences,
          missing_in_lean: "normal_form_assumption_missing_in_lean",
          missing_in_informal: "normal_form_assumption_missing_in_informal"
        ) { |atom| StatementShape.format(atom) }
        Check.new(
          name: "normal_form_comparison",
          status: claims_equal && assumptions_equal ? :pass : :fail,
          details: {
            "claims_equal" => claims_equal,
            "assumptions_equal" => assumptions_equal,
            "informal_claims" => informal_shape.claims.map { |c| StatementShape.format(c) },
            "lean_claims" => lean_shape.claims.map { |c| StatementShape.format(c) },
            "informal_assumptions" => informal_shape.assumptions.map { |a| StatementShape.format(a) },
            "lean_assumptions" => lean_shape.assumptions.map { |a| StatementShape.format(a) },
          },
        )
      end

      def claim_differences(informal_claims, lean_claims, differences)
        count = [informal_claims.length, lean_claims.length].max
        count.times do |index|
          informal = informal_claims[index]
          lean = lean_claims[index]
          next if informal == lean

          differences << Difference.new(
            code: "normal_form_claim_mismatch",
            detail: "claim #{index + 1}: informal #{describe_claim(informal)}, " \
                    "lean #{describe_claim(lean)}",
          )
        end
      end

      def describe_claim(claim)
        claim.nil? ? "(none)" : StatementShape.format(claim)
      end

      def common_connective_structure?(informal_shape, lean_shape)
        quantifier_compatible?(informal_shape, lean_shape) &&
          informal_shape.claim_signatures.uniq.sort ==
            lean_shape.claim_signatures.uniq.sort &&
          informal_shape.assumption_signatures.uniq.sort ==
            lean_shape.assumption_signatures.uniq.sort
      end

      def shadow_check(name, informal_shape, lean_shape, common, differences)
        unless common
          return Check.new(
            name: name, status: :skipped,
            details: {
              "reason" => "no_common_connective_structure",
              "informal_claim_signatures" => informal_shape.claim_signatures,
              "lean_claim_signatures" => lean_shape.claim_signatures,
              "informal_assumption_signatures" => informal_shape.assumption_signatures,
              "lean_assumption_signatures" => lean_shape.assumption_signatures,
            }
          )
        end

        if name == :forward_shadow
          forward_shadow(name, informal_shape, lean_shape, differences)
        else
          backward_shadow(name, informal_shape, lean_shape, differences)
        end
      end

      # Lean ⇒ informal: Lean assumes nothing informal does not assume and
      # claims nothing informal does not claim. Assumptions are weaker (a
      # subset) and claims stronger (a superset) going from informal to
      # Lean if this holds.
      def forward_shadow(name, informal_shape, lean_shape, differences)
        before = differences.length
        add_missing_differences(
          lean_shape.assumptions, informal_shape.assumptions, differences,
          code: "assumption_missing_in_informal"
        ) { |atom| StatementShape.format(atom) }
        add_missing_differences(
          informal_shape.claims, lean_shape.claims, differences,
          code: "claim_missing_in_lean"
        ) { |atom| StatementShape.format(atom) }
        shadow_result(name, "lean_implies_informal", informal_shape, lean_shape,
                      differences, before)
      end

      # Informal ⇒ Lean: informal assumes nothing Lean does not assume and
      # claims nothing Lean does not claim.
      def backward_shadow(name, informal_shape, lean_shape, differences)
        before = differences.length
        add_missing_differences(
          informal_shape.assumptions, lean_shape.assumptions, differences,
          code: "assumption_missing_in_lean"
        ) { |atom| StatementShape.format(atom) }
        add_missing_differences(
          lean_shape.claims, informal_shape.claims, differences,
          code: "claim_missing_in_informal"
        ) { |atom| StatementShape.format(atom) }
        shadow_result(name, "informal_implies_lean", informal_shape, lean_shape,
                      differences, before)
      end

      def shadow_result(name, direction, informal_shape, lean_shape,
                        differences, before)
        Check.new(
          name: name, status: differences.length == before ? :pass : :fail,
          details: {
            "direction" => direction,
            "informal_assumptions" => informal_shape.assumptions.map { |a| StatementShape.format(a) },
            "lean_assumptions" => lean_shape.assumptions.map { |a| StatementShape.format(a) },
            "informal_claims" => informal_shape.claims.map { |c| StatementShape.format(c) },
            "lean_claims" => lean_shape.claims.map { |c| StatementShape.format(c) },
          }
        )
      end

      def compute_status(diagnostics, checks)
        codes = diagnostics.map(&:code)
        return :unparseable if codes.any? { |code| UNPARSEABLE_CODES.include?(code) }
        return :unsupported if codes.any? { |code| UNSUPPORTED_CODES.include?(code) }
        return :aligned if checks.none?(&:fail?)

        :misaligned
      end

      def token_counts(tokens, vocabulary)
        counts = Hash.new(0)
        tokens.each do |token|
          counts[token] += 1 if vocabulary.include?(token)
        end
        counts
      end

      def operand_counts(tokens)
        counts = Hash.new(0)
        tokens.each do |token|
          next unless TokenNormalizer.identifier_token?(token) ||
            TokenNormalizer::NUMBER.match?(token)

          counts[token] += 1
        end
        counts
      end

      def sorted_counts(informal_counts, lean_counts)
        keys = (informal_counts.keys | lean_counts.keys).sort
        {
          "informal" => keys.to_h { |key| [key, informal_counts[key] || 0] }
            .reject { |_, count| count.zero? },
          "lean" => keys.to_h { |key| [key, lean_counts[key] || 0] }
            .reject { |_, count| count.zero? },
        }
      end

      def counts_equal?(left, right)
        left.all? { |key, count| right[key] == count } &&
          right.all? { |key, count| left[key] == count }
      end

      def hash_count_differences(informal_counts, lean_counts, differences,
                                 missing_in_lean:, missing_in_informal:)
        keys = (informal_counts.keys | lean_counts.keys).sort
        keys.each do |key|
          informal = informal_counts[key] || 0
          lean = lean_counts[key] || 0
          next if informal == lean

          differences << if informal > lean
                           Difference.new(
                             code: missing_in_lean,
                             detail: "#{key} (informal #{informal}, lean #{lean})",
                           )
                         else
                           Difference.new(
                             code: missing_in_informal,
                             detail: "#{key} (informal #{informal}, lean #{lean})",
                           )
                         end
        end
      end

      def add_multiset_differences(left, right, differences, missing_in_lean:,
                                   missing_in_informal:, &block)
        add_missing_differences(left, right, differences,
                                code: missing_in_lean, &block)
        add_missing_differences(right, left, differences,
                                code: missing_in_informal, &block)
        differences
      end

      def add_missing_differences(left, right, differences, code:)
        multiset_difference(left, right).each do |item|
          differences << Difference.new(code: code, detail: yield(item))
        end
        differences
      end

      def multiset_difference(left, right)
        remaining = Hash.new(0)
        right.each { |item| remaining[item] += 1 }
        left.each_with_object([]) do |item, result|
          if remaining[item].positive?
            remaining[item] -= 1
          else
            result << item
          end
        end
      end

      def format_binder(triple)
        kind, name, type_tokens = triple
        quantifier = kind == "exists" ? "∃" : "∀"
        suffix = type_tokens.empty? ? "" : " : #{type_tokens.join(' ')}"
        "#{quantifier} #{name}#{suffix}"
      end

      def format_kinds(kinds)
        kinds.empty? ? "(none)" : kinds.join(" ")
      end
    end
  end
end
