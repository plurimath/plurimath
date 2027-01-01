# frozen_string_literal: true

module Plurimath
  module EvaluationRequest
    # Serialized constraint profile (PM 1012): a limit, a result (with its
    # uncertainty), a decision rule and an optional applicability guard yield
    # a verdict with its signed residual, expanded uncertainty, guard band
    # and conditional zone.
    module Constraint
      ENGINE = "plurimath.constraint/1"
      OPERATOR_TOKENS = %w[<= >=].freeze
      KIND_TOKENS = %w[simple guarded].freeze
      CATEGORY_TOKENS = %w[standard expanded].freeze

      module_function

      def call(request)
        envelope = { "schema" => CONSTRAINT_SCHEMA, "engine" => ENGINE,
                     "grammar" => GRAMMAR }
        outcome = evaluate(request)
        EvaluationRequest.canonical(envelope.merge("ok" => true,
                                                   "result" => encode(outcome)))
      rescue InvalidRequest, Plurimath::Math::ParseError,
             Math::Evaluation::Constraint::InvalidInput
        failure(envelope, "code" => "InvalidRequest")
      rescue Quantity::Refusal => e
        failure(envelope, e.wire)
      rescue ::Unitsml::Errors::ParseError => e
        failure(envelope, "code" => "UnitSyntaxError",
                          "parser" => Quantity.syntax(e))
      rescue Plurimath::Errors::Evaluation::DimensionMismatch => e
        failure(envelope, dimension_mismatch_wire(e))
      rescue Plurimath::Errors::Evaluation::UnsupportedExpressionError,
             Plurimath::Errors::Evaluation::MissingVariableError,
             Plurimath::Errors::Evaluation::InvalidBindingError,
             Plurimath::Errors::Evaluation::InvalidBindingKeyError => e
        failure(envelope, "code" => e.class.name.split("::").last,
                          "class" => "error", "detail" => e.message)
      rescue ::Unitsml::Errors::ConversionError => e
        failure(envelope, "code" => "UnitNotConvertible", "class" => "error",
                          "detail" => e.message)
      rescue ::Unitsml::Errors::ScaleOperationError => e
        failure(envelope, "code" => "ScaleOperationError", "class" => "error",
                          "detail" => e.message)
      rescue ::Unitsml::Errors::DimensionMismatchError => e
        failure(envelope, "code" => "DimensionMismatchError",
                          "class" => "error", "detail" => e.message)
      end

      def evaluate(request)
        EvaluationRequest.keys!(request,
                                %w[schema limit result rule guard scope],
                                %w[schema limit result rule])
        limit_spec = request["limit"]
        EvaluationRequest.invalid! unless limit_spec.is_a?(Hash)
        EvaluationRequest.keys!(limit_spec, %w[value unit operator],
                                %w[value unit operator])
        operator = limit_spec["operator"]
        EvaluationRequest.invalid! unless OPERATOR_TOKENS.include?(operator)
        result_spec = request["result"]
        EvaluationRequest.invalid! unless result_spec.is_a?(Hash)
        EvaluationRequest.keys!(result_spec, %w[value unit uncertainty],
                                %w[value unit])
        Math::Evaluation::Constraint.evaluate(
          limit: amount(limit_spec),
          operator: operator,
          result: amount(result_spec),
          rule: rule_spec(request["rule"]),
          uncertainty: (uncertainty_spec(result_spec) if result_spec.key?("uncertainty")),
          guard: (guard_spec(request["guard"]) if request.key?("guard")),
          scope: (scope_spec(request["scope"]) if request.key?("scope")),
        )
      end

      def amount(spec)
        value = spec["value"]
        EvaluationRequest.invalid! unless value.is_a?(String) &&
          value.match?(DECIMAL)
        Math::Evaluation::Constraint::Amount.from_text(
          value, Quantity.unit_formula(spec["unit"])
        )
      end

      def uncertainty_spec(result_spec)
        raw = result_spec["uncertainty"]
        EvaluationRequest.invalid! unless raw.is_a?(Hash)
        EvaluationRequest.keys!(raw, %w[category magnitude unit],
                                %w[category magnitude])
        category = raw["category"]
        EvaluationRequest.invalid! unless CATEGORY_TOKENS.include?(category)
        magnitude = raw["magnitude"]
        EvaluationRequest.invalid! unless magnitude.is_a?(String) &&
          magnitude.match?(DECIMAL)
        value = if raw.key?("unit")
                  Math::Evaluation::Constraint::Amount.from_text(
                    magnitude, Quantity.unit_formula(raw["unit"])
                  )
                else
                  magnitude
                end
        { "category" => category, "magnitude" => value }
      end

      def rule_spec(raw)
        EvaluationRequest.invalid! unless raw.is_a?(Hash)
        kind = raw["kind"]
        EvaluationRequest.invalid! unless KIND_TOKENS.include?(kind)
        if kind == "simple"
          EvaluationRequest.keys!(raw, %w[kind], %w[kind])
          { "kind" => "simple" }
        else
          EvaluationRequest.keys!(raw, %w[kind k], %w[kind k])
          k = raw["k"]
          valid = k.is_a?(Integer) || (k.is_a?(String) && k.match?(DECIMAL))
          EvaluationRequest.invalid! unless valid
          { "kind" => "guarded", "k" => k }
        end
      end

      def guard_spec(raw)
        return raw if [true, false].include?(raw)

        EvaluationRequest.invalid! unless raw.is_a?(Hash)
        return equality_guard(raw) if raw.key?("name")
        return expression_guard(raw) if raw.key?("expression")

        EvaluationRequest.invalid!
      end

      def equality_guard(raw)
        EvaluationRequest.keys!(raw, %w[name equals], %w[name equals])
        name = raw["name"]
        equals = raw["equals"]
        EvaluationRequest.invalid! unless name.is_a?(String) && !name.empty?
        EvaluationRequest.invalid! unless equals.is_a?(String) ||
          equals.is_a?(Integer)
        { "name" => name, "equals" => equals }
      end

      def expression_guard(raw)
        EvaluationRequest.keys!(raw, %w[expression bindings], %w[expression])
        expression = raw["expression"]
        EvaluationRequest.invalid! unless expression.is_a?(String)
        guard = { "expression" => expression }
        guard["bindings"] = bindings_spec(raw["bindings"]) if raw.key?("bindings")
        guard
      end

      def bindings_spec(raw)
        EvaluationRequest.invalid! unless raw.is_a?(Hash)
        raw.to_h do |name, value|
          EvaluationRequest.invalid! unless name.is_a?(String) &&
            name.match?(NAME)
          valid = value.is_a?(Integer) ||
            (value.is_a?(String) && value.match?(DECIMAL))
          EvaluationRequest.invalid! unless valid
          [name, value]
        end
      end

      def scope_spec(raw)
        EvaluationRequest.invalid! unless raw.is_a?(Hash)
        raw.to_h do |name, value|
          EvaluationRequest.invalid! unless name.is_a?(String)
          valid = value.is_a?(String) || value.is_a?(Integer) ||
            value == true || value == false
          EvaluationRequest.invalid! unless valid
          [name, value]
        end
      end

      def encode(outcome)
        result = {
          "applicability" => outcome.applicability.to_s,
          "verdict" => outcome.verdict.to_s.tr("_", "-"),
          "rule" => rule_wire(outcome.rule),
        }
        return result unless outcome.applicable?

        result["residual"] = residual_wire(outcome)
        result["residual_accuracy"] = outcome.exact? ? "exact" : "limited"
        return result unless outcome.rule.guarded?

        result["expanded_uncertainty"] = outcome.expanded_uncertainty_text
        result["guard_band"] = outcome.guard_band_text
        result["zone"] = {
          "lower" => outcome.zone_text[0],
          "upper" => outcome.zone_text[1],
        }
        result
      end

      def rule_wire(rule)
        return { "kind" => "simple" } unless rule.guarded?

        { "kind" => "guarded",
          "k" => Math::Evaluation::Constraint.format_value(rule.k,
                                                           rule.k_places) }
      end

      def residual_wire(outcome)
        quantity = ::Unitsml::Quantity.new(value: outcome.residual,
                                           unit: outcome.residual_formula)
        Quantity.snapshot(quantity).merge(
          "unit" => quantity.norm_text,
          "magnitude" => outcome.residual_text,
        )
      end

      def dimension_mismatch_wire(error)
        {
          "code" => "DimensionMismatch",
          "class" => "error",
          "expected" => dimensions_wire(error.expected),
          "got" => dimensions_wire(error.got),
        }
      end

      def dimensions_wire(dimensions)
        dimensions.transform_values { |power| Quantity.exact_text(power) }
      end

      def failure(envelope, error)
        EvaluationRequest.canonical(envelope.merge("ok" => false,
                                                   "error" => error))
      end
    end
  end
end
