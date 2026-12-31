# frozen_string_literal: true

require "bigdecimal"
require "unitsml"

module Plurimath
  module Math
    module Evaluation
      # PM 1012: the constraint evaluation. A limit expression, a result
      # operand and a decision rule yield a verdict with the signed residual
      # in the limit's unit, the rule, and — under guarded acceptance — the
      # guard band and the conditional zone.
      module Constraint
        UPPER = :le
        LOWER = :ge
        OPERATORS = {
          "<=" => UPPER, "≤" => UPPER, "le" => UPPER,
          ">=" => LOWER, "≥" => LOWER, "ge" => LOWER
        }.freeze
        CATEGORIES = %i[standard expanded].freeze
        DECIMAL = /\A[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?\z/
        INTEGER = /\A[+-]?[0-9]+\z/

        class InvalidInput < ArgumentError; end

        # A quantity value with its accuracy class: exact (an integer or
        # rational) or limited to `places` decimal places (nil when the
        # limited precision has no terminating place, e.g. an irrational
        # unit conversion).
        class Amount
          attr_reader :quantity, :rational, :places, :limited

          def initialize(quantity:, rational:, places:, limited:)
            @quantity = quantity
            @rational = rational
            @places = places
            @limited = limited
          end

          def self.from_quantity(quantity, places: nil, limited: nil)
            unless quantity.is_a?(::Unitsml::Quantity)
              raise InvalidInput, "an amount needs a Unitsml::Quantity"
            end

            rational = Constraint.exact_value(quantity.value, "quantity magnitude")
            value = quantity.value
            limited = value.is_a?(BigDecimal) if limited.nil?
            places = value.precision - value.exponent if limited && places.nil? &&
              value.is_a?(BigDecimal)
            new(quantity: quantity, rational: rational, places: places,
                limited: limited)
          end

          # An exact decimal string: an integer is exact, a decimal is
          # limited to its stated decimal places.
          def self.from_text(text, formula)
            raise InvalidInput, "magnitude must be a decimal string" unless text.is_a?(String) && text.match?(DECIMAL)

            if text.match?(INTEGER)
              rational = Integer(text, 10)
              return new(quantity: ::Unitsml::Quantity.new(value: rational, unit: formula),
                         rational: rational.to_r, places: nil, limited: false)
            end

            rational = Rational(text)
            places = Constraint.decimal_places_of_text(text)
            new(quantity: ::Unitsml::Quantity.new(value: rational, unit: formula),
                rational: rational, places: places, limited: true)
          end

          def exact? = !limited
        end

        # The decision rule as data: simple acceptance, or guarded acceptance
        # with the coverage factor k of its guard band k*U.
        class Rule
          KINDS = {
            "simple" => :simple, "simple_acceptance" => :simple,
            "guarded" => :guarded, "guarded_acceptance" => :guarded
          }.freeze

          attr_reader :kind, :k, :k_places, :k_limited

          def initialize(kind:, coverage_factor: nil)
            @kind = KINDS[kind.to_s]
            raise InvalidInput, "unknown decision rule #{kind.inspect}" unless @kind

            if @kind == :guarded
              @k, @k_places, @k_limited = Constraint.scalar(
                coverage_factor, "coverage factor"
              )
              unless @k.positive?
                raise InvalidInput, "the coverage factor k must be positive"
              end
            elsif !coverage_factor.nil?
              raise InvalidInput, "simple acceptance takes no guard-band factor"
            end
          end

          def guarded? = @kind == :guarded

          def simple? = @kind == :simple
        end

        # The constraint result: the verdict kind, the signed residual, the
        # rule and — under guarded acceptance — the expanded uncertainty,
        # the guard band and the conditional zone.
        class Result
          attr_reader :verdict, :applicability, :rule, :residual, :residual_places,
                      :residual_formula, :residual_exact, :expanded_uncertainty,
                      :expanded_uncertainty_places, :guard_band,
                      :guard_band_places, :zone, :zone_places, :limit_value,
                      :result_value, :diagnostics

          # rubocop:disable-next Metrics/ParameterLists
          def initialize(verdict:, applicability:, rule:, diagnostics: [],
                         residual: nil, residual_places: nil, residual_formula: nil,
                         residual_exact: nil, expanded_uncertainty: nil,
                         expanded_uncertainty_places: nil, guard_band: nil,
                         guard_band_places: nil, zone: nil, zone_places: nil,
                         limit_value: nil, result_value: nil)
            @verdict = verdict
            @applicability = applicability
            @rule = rule
            @diagnostics = diagnostics.freeze
            @residual = residual
            @residual_places = residual_places
            @residual_formula = residual_formula
            @residual_exact = residual_exact
            @expanded_uncertainty = expanded_uncertainty
            @expanded_uncertainty_places = expanded_uncertainty_places
            @guard_band = guard_band
            @guard_band_places = guard_band_places
            @zone = zone
            @zone_places = zone_places
            @limit_value = limit_value
            @result_value = result_value
          end

          def self.inapplicable(rule)
            new(verdict: :inapplicable, applicability: :inapplicable, rule: rule)
          end

          def applicable? = applicability == :applicable

          def exact? = applicable? && @residual_exact == true

          def residual_text
            return nil unless applicable?

            Constraint.format_value(residual, residual_places)
          end

          def expanded_uncertainty_text
            return nil if expanded_uncertainty.nil?

            Constraint.format_value(expanded_uncertainty,
                                    expanded_uncertainty_places)
          end

          def guard_band_text
            return nil if guard_band.nil?

            Constraint.format_value(guard_band, guard_band_places)
          end

          def zone_text
            return nil if zone.nil?

            zone.map { |bound| Constraint.format_value(bound, zone_places) }
          end
        end

        module_function

        # limit, result: Unitsml::Quantity or Amount.
        # operator: "<=" or ">=" (or :le / :ge): result <= limit is an upper
        #   limit, result >= limit a lower limit.
        # rule: Rule or {kind: :simple | :guarded, k: 2}.
        # uncertainty: nil or {category: :standard | :expanded, magnitude: ...}.
        # guard / scope: the applicability guard (PM 1012 clause 8).
        # rubocop:disable-next Metrics/ParameterLists
        def evaluate(limit:, operator:, result:, rule:, uncertainty: nil,
                     guard: nil, scope: nil)
          limit_amount = coerce_amount(limit, "limit")
          result_amount = coerce_amount(result, "result")
          direction = direction(operator)
          decision_rule = coerce_rule(rule)
          unless guard.nil? || applies?(guard, scope)
            return Result.inapplicable(decision_rule)
          end

          limit_dimensions = dimensions_of(limit_amount, "limit")
          result_dimensions = dimensions_of(result_amount, "result")
          check_dimensions!(limit_dimensions, result_dimensions)
          target_formula = limit_amount.quantity.formula
          result_in_limit = convert_amount(result_amount, target_formula)

          uncertainty_amount = nil
          unless uncertainty.nil?
            category, amount = coerce_uncertainty(uncertainty, result_amount)
            check_dimensions!(limit_dimensions, dimensions_of(amount, "uncertainty"))
            uncertainty_amount = {
              category: category,
              amount: convert_amount(amount, target_formula),
            }
          end

          decide(direction: direction, rule: decision_rule,
                 limit: limit_amount, result: result_in_limit,
                 uncertainty: uncertainty_amount)
        end

        def decide(direction:, rule:, limit:, result:, uncertainty:)
          residual_places = additive_places(
            limit.places, limit.limited, result.places, result.limited
          )
          residual = Series.round_half_up(result.rational - limit.rational,
                                          residual_places)
          attributes = {
            rule: rule,
            residual: residual,
            residual_places: residual_places,
            residual_formula: limit.quantity.formula,
            residual_exact: !(limit.limited || result.limited),
            limit_value: limit.rational,
            result_value: result.rational,
            diagnostics: [],
          }
          if rule.guarded?
            unless uncertainty
              raise InvalidInput,
                    "guarded acceptance requires the result's uncertainty"
            end

            attributes.merge!(guarded(direction: direction, rule: rule,
                                      limit: limit, result: result,
                                      uncertainty: uncertainty))
          else
            attributes[:verdict] = simple_verdict(direction, result.rational,
                                                  limit.rational)
            attributes[:applicability] = :applicable
          end
          Result.new(**attributes)
        end

        def simple_verdict(direction, result_value, limit_value)
          satisfied = direction == UPPER ? result_value <= limit_value : result_value >= limit_value
          satisfied ? :satisfied : :not_satisfied
        end

        def guarded_verdict(direction, result_value, limit_value, band)
          case direction
          when UPPER
            return :not_satisfied if result_value > limit_value
            return :satisfied if result_value < limit_value - band
          when LOWER
            return :not_satisfied if result_value < limit_value
            return :satisfied if result_value > limit_value + band
          end
          :conditional
        end

        def guarded(direction:, rule:, limit:, result:, uncertainty:)
          category = uncertainty[:category]
          amount = uncertainty[:amount]
          expanded, expanded_places, expanded_limited = expanded_amount(
            category, amount, rule
          )
          band, band_places, band_limited = product(
            rule.k, rule.k_places, rule.k_limited,
            expanded, expanded_places, expanded_limited
          )
          zone_places = additive_places(
            limit.places, limit.limited, band_places, band_limited
          )
          zone = zone_bounds(direction, limit.rational, band)
          {
            verdict: guarded_verdict(direction, result.rational,
                                     limit.rational, band),
            applicability: :applicable,
            expanded_uncertainty: expanded,
            expanded_uncertainty_places: expanded_places,
            guard_band: band,
            guard_band_places: band_places,
            zone: zone.map { |bound| Series.round_half_up(bound, zone_places) },
            zone_places: zone_places,
          }
        end

        # The expanded uncertainty U: the stated expanded magnitude, or k*u
        # for a stated standard uncertainty (PM 1011 clause 6.3).
        def expanded_amount(category, amount, rule)
          if category == :expanded
            [amount.rational, amount.places, amount.limited]
          else
            product(rule.k, rule.k_places, rule.k_limited,
                    amount.rational, amount.places, amount.limited)
          end
        end

        # The guard band is k*U (PM 1012 clause 6.2).
        def product(a_value, a_places, a_limited, b_value, b_places, b_limited)
          [a_value * b_value,
           multiply_places(a_places, a_limited, b_places, b_limited),
           a_limited || b_limited]
        end

        def multiply_places(a_places, a_limited, b_places, b_limited)
          return nil unless a_limited || b_limited

          if a_limited && b_limited
            a_places && b_places ? a_places + b_places : nil
          elsif a_limited
            a_places
          else
            b_places
          end
        end

        def additive_places(a_places, a_limited, b_places, b_limited)
          return nil unless a_limited || b_limited
          return a_places unless b_limited
          return b_places unless a_limited
          return nil if a_places.nil? || b_places.nil?

          [a_places, b_places].min
        end

        def zone_bounds(direction, limit_value, band)
          if direction == UPPER
            [limit_value - band, limit_value]
          else
            [limit_value, limit_value + band]
          end
        end

        def coerce_amount(value, label)
          case value
          when Amount then value
          when ::Unitsml::Quantity then Amount.from_quantity(value)
          else
            raise InvalidInput,
                  "#{label} must be a Unitsml::Quantity or Constraint::Amount"
          end
        end

        def coerce_rule(rule)
          return rule if rule.is_a?(Rule)
          unless rule.is_a?(Hash)
            raise InvalidInput, "rule must be a Hash or Constraint::Rule"
          end

          kind = rule.key?(:kind) ? rule[:kind] : rule["kind"]
          k = rule.key?(:k) ? rule[:k] : rule["k"]
          Rule.new(kind: kind, coverage_factor: k)
        end

        def coerce_uncertainty(uncertainty, result_amount)
          unless uncertainty.is_a?(Hash)
            raise InvalidInput, "uncertainty must be a Hash"
          end

          category = uncertainty.key?(:category) ? uncertainty[:category] : uncertainty["category"]
          category = category.to_s.tr("-", "_").to_sym
          unless CATEGORIES.include?(category)
            raise InvalidInput, "uncertainty category must be standard or expanded"
          end

          has_magnitude = uncertainty.key?(:magnitude) || uncertainty.key?("magnitude")
          magnitude = uncertainty.key?(:magnitude) ? uncertainty[:magnitude] : uncertainty["magnitude"]
          unless has_magnitude
            raise InvalidInput, "uncertainty magnitude is required"
          end

          amount = coerce_magnitude(magnitude, result_amount)
          if amount.rational.negative?
            raise InvalidInput, "uncertainty magnitude must be nonnegative"
          end

          [category, amount]
        end

        def coerce_magnitude(magnitude, result_amount)
          case magnitude
          when Amount then magnitude
          when ::Unitsml::Quantity then Amount.from_quantity(magnitude)
          when Integer, Rational, BigDecimal
            unit = result_amount.quantity.formula
            Amount.from_quantity(::Unitsml::Quantity.new(value: magnitude,
                                                         unit: unit))
          when String
            Amount.from_text(magnitude, result_amount.quantity.formula)
          else
            raise InvalidInput,
                  "uncertainty magnitude must be an exact quantity or decimal"
          end
        end

        def direction(operator)
          direction = OPERATORS[operator.to_s]
          raise InvalidInput, "limit operator must be <= or >=" unless direction

          direction
        end

        def dimensions_of(amount, label)
          dimensions = amount.quantity.dimension_vector
          if dimensions.nil?
            raise Errors::Evaluation::UnsupportedExpressionError,
                  "#{label} unit dimension is unknown"
          end

          dimensions
        end

        def check_dimensions!(expected, got)
          return if expected == got

          raise Errors::Evaluation::DimensionMismatch.new(expected: expected,
                                                          got: got)
        end

        def convert_amount(amount, target_formula)
          source_formula = amount.quantity.formula
          return amount if same_unit?(source_formula, target_formula)

          converted = amount.quantity.convert_to(target_formula).value
          rational = exact_value(converted, "converted magnitude")
          places = amount.limited ? Series.decimal_places_of(rational) : nil
          Amount.new(
            quantity: ::Unitsml::Quantity.new(value: rational,
                                              unit: target_formula),
            rational: rational,
            places: places,
            limited: amount.limited,
          )
        end

        def same_unit?(source, target)
          return source.nil? && target.nil? if source.nil? || target.nil?
          return false unless source.is_a?(::Unitsml::Formula) &&
            target.is_a?(::Unitsml::Formula)

          source.norm_text == target.norm_text
        end

        def applies?(guard, scope)
          value = evaluate_guard(guard, scope)
          unless [true, false].include?(value)
            raise Errors::Evaluation::UnsupportedExpressionError,
                  "applicability guard does not evaluate to a boolean"
          end

          value
        end

        def evaluate_guard(guard, scope)
          case guard
          when true, false
            guard
          when Math::Formula
            Evaluator.new(guard, scope || {}, mode: :strict).evaluate.value
          when Hash
            evaluate_hash_guard(guard, scope || {})
          else
            raise InvalidInput, "guard must be a Formula, a Hash, true or false"
          end
        end

        def evaluate_hash_guard(guard, scope)
          name = guard.key?(:name) ? guard[:name] : guard["name"]
          unless name.nil?
            return name_guard(guard, name, scope)
          end

          expression = guard.key?(:expression) ? guard[:expression] : guard["expression"]
          unless expression.is_a?(String)
            raise InvalidInput, "guard must name a condition or an expression"
          end

          bindings = if guard.key?(:bindings)
                       guard[:bindings]
                     elsif guard.key?("bindings")
                       guard["bindings"]
                     else
                       scope
                     end
          unless bindings.is_a?(Hash)
            raise InvalidInput, "guard expression bindings must be a Hash"
          end

          formula = Math.parse(expression, :asciimath)
          Evaluator.new(formula, bindings, mode: :strict).evaluate.value
        end

        def name_guard(guard, name, scope)
          has_equals = guard.key?(:equals) || guard.key?("equals")
          raise InvalidInput, "a name guard needs an equals value" unless has_equals

          expected = guard.key?(:equals) ? guard[:equals] : guard["equals"]
          actual = scope_value(scope, name)
          Series.label_match?(actual, expected)
        end

        def scope_value(scope, name)
          if scope.key?(name)
            scope[name]
          elsif name.is_a?(String) && scope.key?(name.to_sym)
            scope[name.to_sym]
          else
            raise Errors::Evaluation::MissingVariableError, name
          end
        end

        def scalar(value, label)
          case value
          when Integer, Rational
            [value.to_r, nil, false]
          when BigDecimal
            unless value.finite?
              raise InvalidInput, "#{label} must be finite"
            end

            [value.to_r, value.precision - value.exponent, true]
          when String
            unless value.match?(DECIMAL)
              raise InvalidInput, "invalid #{label} #{value.inspect}"
            end

            if value.match?(INTEGER)
              [Integer(value, 10).to_r, nil, false]
            else
              [Rational(value), decimal_places_of_text(value), true]
            end
          else
            raise InvalidInput,
                  "#{label} must be an exact integer, rational or decimal"
          end
        end

        def exact_value(value, label)
          case value
          when Integer, Rational then value.to_r
          when BigDecimal
            raise InvalidInput, "#{label} is not finite" unless value.finite?

            value.to_r
          else
            raise InvalidInput,
                  "#{label} must be an exact integer, rational or decimal"
          end
        end

        def decimal_places_of_text(text)
          mantissa, exponent_text = text.split(/[eE]/, 2)
          exponent = exponent_text ? Integer(exponent_text, 10) : 0
          fractional = mantissa.include?(".") ? mantissa.split(".", 2).last.length : 0
          fractional - exponent
        end

        def format_value(rational, places)
          places.nil? ? Series.decimal_text(rational) : Series.format_decimal(rational, places)
        end
      end
    end
  end
end
