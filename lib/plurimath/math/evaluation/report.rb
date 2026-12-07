# frozen_string_literal: true

module Plurimath
  module Math
    module Evaluation
      # The JCGM 100:2008 7.2.2 reporting stage: an estimate and its
      # uncertainty rounded for the final statement. The uncertainty keeps
      # `significant_digits` significant digits (two by default) and the
      # estimate is rounded to the last place the uncertainty keeps. Both
      # round half-up in exact arithmetic, so the reported numbers never pass
      # through a binary float or BigDecimal's context.
      #
      # decimal_exponent is the power of ten of the last place both numbers
      # keep (-3 for thousandths, 4 for ten-thousands). It is nil when the
      # uncertainty is zero: nothing then constrains the estimate, which is
      # kept as given.
      class Report
        DEFAULT_SIGNIFICANT_DIGITS = 2
        # 7.2.2: the uncertainty stated on its own, or in brackets after the
        # estimate as its digits (:concise) or as its value (:absolute).
        NOTATIONS = %i[separate concise absolute].freeze

        attr_reader :estimate, :uncertainty, :decimal_exponent, :significant_digits

        def initialize(estimate:, uncertainty:, significant_digits: DEFAULT_SIGNIFICANT_DIGITS)
          unless significant_digits.is_a?(Integer) && (1..12).cover?(significant_digits)
            raise Gum::InvalidInput, "significant_digits must lie in 1..12"
          end

          spread = Gum.exact(uncertainty)
          raise Gum::InvalidInput, "uncertainty must not be negative" if spread.negative?

          @significant_digits = significant_digits
          exact_estimate = Gum.exact(estimate)
          @estimate = exact_estimate
          @uncertainty = spread
          return if spread.zero?

          @decimal_exponent = Gum.retained_decimal_exponent(spread, significant_digits)
          @uncertainty = Gum.rounded_to_decimal_exponent(spread, decimal_exponent)
          @estimate = Gum.rounded_to_decimal_exponent(exact_estimate, decimal_exponent)
        end

        # The estimate as the statement writes it: its last digit is the one
        # the uncertainty keeps, so trailing zeros are kept.
        def estimate_text
          text(estimate)
        end

        def uncertainty_text
          text(uncertainty)
        end

        # The digits in brackets in the concise form: the uncertainty without
        # its decimal marker and leading zeros (0.000 35 is "35").
        def concise_digits
          digits = uncertainty_text.delete(".").sub(/\A0+/, "")
          digits.empty? ? "0" : digits
        end

        # The 7.2.2 statements. :separate yields the estimate's statement and
        # the uncertainty's; :concise and :absolute yield one statement.
        def statements(notation: :separate, unit: nil)
          unless NOTATIONS.include?(notation)
            raise Gum::InvalidInput, "notation must be one of #{NOTATIONS.join(', ')}"
          end

          suffix = unit ? " #{unit}" : ""
          case notation
          when :separate
            ["#{estimate_text}#{suffix}", "u = #{uncertainty_text}#{suffix}"]
          when :concise
            ["#{estimate_text}(#{concise_digits})#{suffix}"]
          else
            ["#{estimate_text}(#{uncertainty_text})#{suffix}"]
          end
        end

        # The display node that carries this report. The node records these
        # numbers as written; the rounding is done here, once.
        def to_uncertainty(notation: :concise, unit: nil)
          Math::Function::Uncertainty.new(
            Math::Number.new(estimate_text),
            category: :standard,
            magnitude: Math::Number.new(uncertainty_text),
            notation: notation,
            unit: unit,
          )
        end

        def ==(other)
          other.class == self.class &&
            other.estimate == estimate &&
            other.uncertainty == uncertainty &&
            other.significant_digits == significant_digits
        end

        private

        def text(value)
          return as_written(value) unless decimal_exponent

          digits = (value / (Rational(10)**decimal_exponent)).to_i.abs.to_s
          if decimal_exponent.negative?
            places = -decimal_exponent
            digits = digits.rjust(places + 1, "0")
            digits = "#{digits[0...-places]}.#{digits[-places..]}"
          else
            digits = digits.ljust(digits.length + decimal_exponent, "0")
          end
          value.negative? ? "-#{digits}" : digits
        end

        # An unconstrained estimate: its exact decimal when it has one.
        def as_written(value)
          return value.to_s unless value.is_a?(Rational)

          denominator = value.denominator
          counts = [2, 5].map do |prime|
            count = 0
            while denominator.modulo(prime).zero?
              denominator /= prime
              count += 1
            end
            count
          end
          return value.to_s unless denominator == 1

          places = counts.max
          digits = (value * (Rational(10)**places)).to_i.abs.to_s
          digits = "#{digits[0...-places]}.#{digits[-places..]}" if places.positive?
          value.negative? ? "-#{digits}" : digits
        end
      end
    end
  end
end
