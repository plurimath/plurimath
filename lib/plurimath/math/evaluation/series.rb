# frozen_string_literal: true

require "bigdecimal"
require "unitsml"

module Plurimath
  module Math
    module Evaluation
      # PM 1011 clause 8: the series value and the aggregations.
      #
      # A series is the ordered quantity values with an optional index axis
      # and one unit. Every element carries the unit; a mixed-unit series
      # is a construction refusal per PM 1009's coherence. The statistics
      # follow JCGM 100 4.2.3: the experimental standard deviation is the
      # n-1 form, mean_of carries the series' unit, and the type A standard
      # uncertainty of the mean is s/sqrt(n) as a PM 1002 standard-category
      # uncertainty at the series' unit.
      class Series
        DEFAULT_GUARD_DIGITS = 12
        MAX_GUARD_DIGITS = 100

        class InvalidSeries < ArgumentError; end

        # The experimental standard deviation of a series: the quantity at
        # the series' unit, the exact sample variance and its degrees of
        # freedom. exact? is false when the standard deviation was rounded
        # to guard_digits significant digits (an irrational root).
        class Measure
          attr_reader :quantity, :variance, :count, :degrees_of_freedom, :guard_digits

          def initialize(quantity:, variance:, count:, degrees_of_freedom:,
                         guard_digits:, exact:)
            @quantity = quantity
            @variance = variance
            @count = count
            @degrees_of_freedom = degrees_of_freedom
            @guard_digits = guard_digits
            @exact = exact
          end

          def exact? = @exact
        end

        # The type A standard uncertainty of the series mean (PM 1011
        # clause 8): s/sqrt(n) as a PM 1002 standard-category uncertainty at
        # the series' unit.
        class TypeA
          attr_reader :mean, :standard_deviation, :standard_uncertainty,
                      :sample_variance, :variance_of_mean, :count,
                      :degrees_of_freedom, :guard_digits

          # rubocop:disable-next Metrics/ParameterLists
          def initialize(mean:, standard_deviation:, standard_uncertainty:,
                         sample_variance:, variance_of_mean:, count:,
                         degrees_of_freedom:, guard_digits:,
                         standard_uncertainty_exact:)
            @mean = mean
            @standard_deviation = standard_deviation
            @standard_uncertainty = standard_uncertainty
            @sample_variance = sample_variance
            @variance_of_mean = variance_of_mean
            @count = count
            @degrees_of_freedom = degrees_of_freedom
            @guard_digits = guard_digits
            @standard_uncertainty_exact = standard_uncertainty_exact
          end

          def exact?
            standard_deviation.exact? && @standard_uncertainty_exact
          end

          def standard_uncertainty_exact? = @standard_uncertainty_exact

          # The PM 1002 standard-category uncertainty node at the series'
          # unit. The node records reported numbers as stated; a
          # non-terminating mean or uncertainty is stated to guard_digits
          # significant digits.
          def uncertainty_node
            Math::Function::Uncertainty.new(
              Math::Number.new(Series.plain_decimal(mean.value, guard_digits)),
              category: :standard,
              magnitude: Math::Number.new(
                Series.plain_decimal(standard_uncertainty.value, guard_digits),
              ),
              unit: Math::Function::Unitsml.new(mean.norm_text),
            )
          end
        end

        attr_reader :quantities, :axis, :magnitudes, :formula

        # elements: an Array of Unitsml::Quantity, all in one unit.
        # axis: an optional index axis (the time, the position, the
        # temperature) with one label per element.
        def initialize(elements, axis: nil)
          unless elements.is_a?(Array) && !elements.empty?
            raise InvalidSeries, "a series needs at least one quantity value"
          end

          @quantities = elements.map { |element| validate_element(element) }.freeze
          @formula = @quantities.first.formula
          validate_coherence!
          @axis = normalize_axis(axis)
          @magnitudes = @quantities.map do |quantity|
            Series.exact_magnitude(quantity.value)
          end.freeze
        end

        # Magnitudes in one unit expression, each an exact Integer, Rational,
        # BigDecimal or decimal String.
        def self.from_magnitudes(magnitudes, unit:, axis: nil)
          unless magnitudes.is_a?(Array) && !magnitudes.empty?
            raise InvalidSeries, "a series needs at least one quantity value"
          end

          formula = unit.is_a?(::Unitsml::Formula) ? unit : ::Unitsml.parse(unit.to_s)
          elements = magnitudes.map do |value|
            ::Unitsml::Quantity.new(value: exact_magnitude(value), unit: formula)
          end
          new(elements, axis: axis)
        end

        # The aggregates refuse a non-series operand with the typed error of
        # PM 1011 clause 9.
        def self.check!(operand)
          raise Errors::Evaluation::NotASeries, operand unless operand.is_a?(Series)

          operand
        end

        def self.count_of(operand) = check!(operand).count
        def self.min_of(operand) = check!(operand).min_of
        def self.max_of(operand) = check!(operand).max_of
        def self.mean_of(operand) = check!(operand).mean_of

        def self.stddev_of(operand, guard_digits: DEFAULT_GUARD_DIGITS)
          check!(operand).stddev_of(guard_digits: guard_digits)
        end

        def self.type_a(operand, guard_digits: DEFAULT_GUARD_DIGITS)
          check!(operand).type_a(guard_digits: guard_digits)
        end

        def self.at(operand, index) = check!(operand).at(index)

        def count = @quantities.length

        def unit = @formula&.norm_text

        def min_of = quantity(@magnitudes.min)

        def max_of = quantity(@magnitudes.max)

        def mean_of = quantity(@magnitudes.sum / Rational(count))

        # JCGM 100 4.2.3: the experimental standard deviation, n-1 form.
        def stddev_of(guard_digits: DEFAULT_GUARD_DIGITS)
          validate_guard_digits!(guard_digits)
          ensure_sample_size!
          statistics = Gum.type_a(@magnitudes)
          magnitude, exact = Series.sqrt(statistics[:sample_variance], guard_digits)
          Measure.new(
            quantity: quantity(magnitude),
            variance: statistics[:sample_variance],
            count: count,
            degrees_of_freedom: count - 1,
            guard_digits: guard_digits,
            exact: exact,
          )
        end

        # The type A standard uncertainty of the mean: s/sqrt(n).
        def type_a(guard_digits: DEFAULT_GUARD_DIGITS)
          validate_guard_digits!(guard_digits)
          ensure_sample_size!
          statistics = Gum.type_a(@magnitudes)
          deviation, deviation_exact = Series.sqrt(statistics[:sample_variance], guard_digits)
          uncertainty, uncertainty_exact = Series.sqrt(statistics[:variance], guard_digits)
          TypeA.new(
            mean: quantity(statistics[:mean]),
            standard_deviation: Measure.new(
              quantity: quantity(deviation),
              variance: statistics[:sample_variance],
              count: count,
              degrees_of_freedom: count - 1,
              guard_digits: guard_digits,
              exact: deviation_exact,
            ),
            standard_uncertainty: quantity(uncertainty),
            sample_variance: statistics[:sample_variance],
            variance_of_mean: statistics[:variance],
            count: count,
            degrees_of_freedom: count - 1,
            guard_digits: guard_digits,
            standard_uncertainty_exact: uncertainty_exact,
          )
        end

        # The index access series.at(t): the axis label t when the series
        # has an axis, the zero-based position t otherwise.
        def at(index)
          quantity(@magnitudes.fetch(position_of(index)))
        end

        def position_of(index)
          if @axis
            position = @axis.index { |label| Series.label_match?(label, index) }
            raise InvalidSeries, "no axis index #{index.inspect}" if position.nil?
          else
            position = Series.position_index(index)
            unless position && position >= 0 && position < count
              raise InvalidSeries, "position #{index.inspect} out of range"
            end
          end
          position
        end

        def ==(other)
          other.is_a?(Series) && quantities == other.quantities && axis == other.axis
        end

        # -- exact arithmetic helpers -------------------------------------

        def self.exact_magnitude(value)
          Gum.exact(value)
        rescue Gum::InvalidInput
          raise InvalidSeries,
                "series magnitudes need exact integers, rationals or decimal strings"
        end

        # sqrt of an exact rational: exact when the root is rational,
        # otherwise rounded half-up to guard_digits significant digits.
        # Returns [value, exact?].
        def self.sqrt(value, guard_digits)
          exact = exact_square_root(value)
          return [exact, true] if exact

          work = guard_digits + 4
          approximation = Accuracy.with_decimal_context do
            BigDecimal(value.numerator, work).div(value.denominator, work).sqrt(work)
          end
          rational = approximation.to_r
          exponent = Gum.decimal_exponent(rational) - guard_digits + 1
          [Gum.rounded_to_decimal_exponent(rational, exponent), false]
        end

        def self.exact_square_root(value)
          rational = Gum.exact(value)
          return nil if rational.negative?

          numerator = Integer.sqrt(rational.numerator)
          denominator = Integer.sqrt(rational.denominator)
          return nil unless numerator * numerator == rational.numerator &&
            denominator * denominator == rational.denominator

          Rational(numerator, denominator)
        end

        # Exact decimal text when the rational terminates, rational text
        # ("7/3") otherwise.
        def self.decimal_text(value)
          rational = Gum.exact(value)
          places = decimal_places_of(rational)
          places ? format_decimal(rational, places) : rational.to_s
        end

        # Plain decimal text (no exponent, no rational slash) for the
        # reported fields of a PM 1002 uncertainty node.
        def self.plain_decimal(value, guard_digits)
          rational = Gum.exact(value)
          unless decimal_places_of(rational)
            exponent = Gum.decimal_exponent(rational.abs) - guard_digits + 1
            rational = Gum.rounded_to_decimal_exponent(rational, exponent)
          end
          format_decimal(rational, decimal_places_of(rational))
        end

        # The decimal places of a terminating rational, nil otherwise.
        def self.decimal_places_of(rational)
          denominator = rational.denominator
          twos = 0
          fives = 0
          while denominator.even?
            denominator /= 2
            twos += 1
          end
          while (denominator % 5).zero?
            denominator /= 5
            fives += 1
          end
          denominator == 1 ? [twos, fives].max : nil
        end

        def self.format_decimal(value, places)
          rounded = round_half_up(value, places)
          scaled = (rounded * (10**places)).to_i
          sign = scaled.negative? ? "-" : ""
          digits = scaled.abs.to_s.rjust(places + 1, "0")
          text = if places.positive?
                   "#{digits[0...-places]}.#{digits[-places..]}"
                 elsif places.negative?
                   "#{digits}#{'0' * -places}"
                 else
                   digits
                 end
          "#{sign}#{text}"
        end

        def self.round_half_up(value, places)
          return value if places.nil?

          scale = 10**places
          scaled = value * scale
          quotient, remainder = scaled.numerator.abs.divmod(scaled.denominator)
          quotient += 1 if 2 * remainder >= scaled.denominator
          Rational(scaled.negative? ? -quotient : quotient) / scale
        end

        def self.position_index(index)
          return index if index.is_a?(Integer)
          return Integer(index, 10) if index.is_a?(String) && index.match?(/\A-?\d+\z/)

          nil
        rescue ArgumentError
          nil
        end

        def self.label_match?(label, sought)
          return true if label == sought

          if numeric_label?(label) && numeric_label?(sought)
            Gum.exact(label) == Gum.exact(sought)
          else
            label.to_s == sought.to_s
          end
        end

        def self.numeric_label?(value)
          value.is_a?(Integer) || value.is_a?(Rational) ||
            value.is_a?(BigDecimal) ||
            (value.is_a?(String) &&
              value.match?(/\A[+-]?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)\z/))
        end

        private

        def validate_element(element)
          unless element.is_a?(::Unitsml::Quantity)
            raise InvalidSeries, "a series element must be a Unitsml::Quantity"
          end

          Series.exact_magnitude(element.value)
          if element.dimension_vector.nil?
            raise Errors::Evaluation::UnsupportedExpressionError,
                  "series unit dimension is unknown"
          end

          element
        end

        def validate_coherence!
          first = @quantities.first
          expected = first.dimension_vector
          unit_text = first.norm_text
          @quantities.drop(1).each do |quantity|
            dimensions = quantity.dimension_vector
            unless dimensions == expected
              raise Errors::Evaluation::DimensionMismatch.new(
                expected: expected, got: dimensions,
              )
            end
            next if quantity.norm_text == unit_text

            raise InvalidSeries,
                  "mixed-unit series: expected #{unit_text}, got #{quantity.norm_text}"
          end
        end

        def normalize_axis(axis)
          return nil if axis.nil?

          unless axis.is_a?(Array) && axis.length == @quantities.length
            raise InvalidSeries, "the axis length must equal the element count"
          end

          axis.dup.freeze
        end

        def quantity(value)
          ::Unitsml::Quantity.new(value: Gum.exact(value), unit: @formula)
        end

        def validate_guard_digits!(guard_digits)
          return if guard_digits.is_a?(Integer) &&
            (1..MAX_GUARD_DIGITS).cover?(guard_digits)

          raise InvalidSeries,
                "guard_digits must be an Integer in 1..#{MAX_GUARD_DIGITS}"
        end

        def ensure_sample_size!
          return if count >= 2

          raise Errors::Evaluation::UnsupportedExpressionError,
                "a series statistic needs at least two observations"
        end
      end
    end
  end
end
