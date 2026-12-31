# frozen_string_literal: true

module Plurimath
  module EvaluationRequest
    # Serialized series profile (PM 1011 clause 8): the series aggregations,
    # the type A loop end to end, and the exact-decimal wire encodings.
    module Series
      ENGINE = "plurimath.series/1"
      OPERATIONS = %w[count_of min_of max_of mean_of stddev_of at type_a
                      propagate].freeze
      DEFAULT_GUARD_DIGITS = 12
      MAX_GUARD_DIGITS = 100
      MAX_ELEMENTS = 4096
      MAX_AXIS_BYTES = 1024
      PROBABILITY_RANGE = (1r / 2)..(999r / 1000)

      module_function

      def call(request)
        envelope = { "schema" => SERIES_SCHEMA, "engine" => ENGINE,
                     "grammar" => GRAMMAR }
        EvaluationRequest.keys!(
          request,
          %w[schema operation series index expression variable probability
             guard_digits],
          %w[schema operation series],
        )
        operation = request["operation"]
        EvaluationRequest.invalid! unless OPERATIONS.include?(operation)
        digits = guard_digits(request)
        probability = probability(request, digits)
        validate_operation_keys!(request, operation)
        series = series(request["series"])
        result = evaluate(operation, series, request, digits, probability)
        EvaluationRequest.canonical(envelope.merge("ok" => true,
                                                   "result" => result))
      rescue InvalidRequest, Math::Evaluation::Series::InvalidSeries
        failure(envelope, "code" => "InvalidRequest")
      rescue Quantity::Refusal => e
        failure(envelope, e.wire)
      rescue ::Unitsml::Errors::ParseError => e
        failure(envelope, "code" => "UnitSyntaxError",
                          "parser" => Quantity.syntax(e))
      rescue Plurimath::Errors::Evaluation::DimensionMismatch => e
        failure(envelope, dimension_mismatch_wire(e))
      rescue Plurimath::Errors::Evaluation::NotASeries
        failure(envelope, "code" => "NotASeries", "class" => "error")
      rescue Plurimath::Errors::Evaluation::UnsupportedExpressionError,
             Plurimath::Errors::Evaluation::InvalidBindingError,
             Plurimath::Errors::Evaluation::MissingVariableError => e
        failure(envelope, "code" => e.class.name.split("::").last,
                          "class" => "error", "detail" => e.message)
      rescue Math::Evaluation::Gum::InvalidInput,
             Math::Evaluation::Gum::UnsupportedModel => e
        failure(envelope, "code" => "UnsupportedExpressionError",
                          "class" => "error", "detail" => e.message)
      end

      def validate_operation_keys!(request, operation)
        EvaluationRequest.invalid! if operation != "at" && request.key?("index")
        EvaluationRequest.invalid! if operation == "at" && !request.key?("index")
        return if operation == "propagate"

        %w[expression variable probability].each do |key|
          EvaluationRequest.invalid! if request.key?(key)
        end
      end

      def guard_digits(request)
        raw = request["guard_digits"]
        return DEFAULT_GUARD_DIGITS if raw.nil?

        EvaluationRequest.invalid! unless integral?(raw)
        digits = raw.to_i
        unless (1..MAX_GUARD_DIGITS).cover?(digits)
          EvaluationRequest.invalid!
        end

        digits
      end

      def probability(request, digits)
        return nil unless request.key?("probability")

        text = request["probability"]
        EvaluationRequest.invalid! unless text.is_a?(String) && text.match?(DECIMAL)
        value = Rational(text)
        EvaluationRequest.invalid! unless PROBABILITY_RANGE.cover?(value)
        EvaluationRequest.invalid! unless (1..8).cover?(digits)

        text
      end

      def integral?(value)
        (value.is_a?(Integer) || value.is_a?(Float)) && value.finite? &&
          value == value.to_i
      end

      def series(raw)
        EvaluationRequest.invalid! unless raw.is_a?(Hash)
        EvaluationRequest.keys!(raw, %w[values unit axis], %w[values unit])
        values = values(raw["values"])
        unit = Quantity.unit_formula(raw["unit"])
        axis = axis(raw["axis"], values.length)
        Math::Evaluation::Series.from_magnitudes(values, unit: unit, axis: axis)
      end

      def values(raw)
        EvaluationRequest.invalid! unless raw.is_a?(Array) &&
          !raw.empty? && raw.length <= MAX_ELEMENTS
        raw.map do |text|
          EvaluationRequest.invalid! unless text.is_a?(String) &&
            text.match?(DECIMAL)
          Rational(text)
        end
      end

      def axis(raw, count)
        return nil if raw.nil?

        unless raw.is_a?(Array) && raw.length == count
          EvaluationRequest.invalid!
        end
        raw.map do |label|
          EvaluationRequest.invalid! unless label.is_a?(String) ||
            label.is_a?(Integer)
          if label.is_a?(String) && label.bytesize > MAX_AXIS_BYTES
            EvaluationRequest.invalid!
          end

          label
        end
      end

      def evaluate(operation, series, request, digits, probability)
        case operation
        when "count_of"
          { "operation" => "count_of", "count" => series.count.to_s }
        when "min_of"
          quantity_result(operation, series.min_of)
        when "max_of"
          quantity_result(operation, series.max_of)
        when "mean_of"
          quantity_result(operation, series.mean_of)
        when "stddev_of"
          stddev_result(series, digits)
        when "at"
          at_result(series, request.fetch("index"))
        when "type_a"
          type_a_result(series, digits)
        when "propagate"
          propagate_result(series, request, digits, probability)
        end
      end

      def quantity_result(operation, quantity)
        {
          "operation" => operation,
          "value" => quantity_wire(quantity, magnitude_text(quantity)),
        }
      end

      def stddev_result(series, digits)
        measure = series.stddev_of(guard_digits: digits)
        {
          "operation" => "stddev_of",
          "count" => measure.count.to_s,
          "degrees_of_freedom" => measure.degrees_of_freedom.to_s,
          "sample_variance" => decimal_text(measure.variance),
          "standard_deviation" => magnitude_text(measure.quantity),
          "standard_deviation_exact" => measure.exact?,
          "guard_digits" => digits,
          "value" => quantity_wire(measure.quantity,
                                   magnitude_text(measure.quantity)),
        }
      end

      def type_a_result(series, digits)
        type_a_wire(series.type_a(guard_digits: digits))
      end

      def type_a_wire(type_a)
        {
          "operation" => "type_a",
          "count" => type_a.count.to_s,
          "degrees_of_freedom" => type_a.degrees_of_freedom.to_s,
          "mean" => quantity_wire(type_a.mean, magnitude_text(type_a.mean)),
          "sample_variance" => decimal_text(type_a.sample_variance),
          "variance_of_mean" => decimal_text(type_a.variance_of_mean),
          "standard_deviation" => magnitude_text(type_a.standard_deviation.quantity),
          "standard_deviation_exact" => type_a.standard_deviation.exact?,
          "standard_uncertainty" => magnitude_text(type_a.standard_uncertainty),
          "standard_uncertainty_exact" => type_a.standard_uncertainty_exact?,
          "guard_digits" => type_a.guard_digits,
          "uncertainty" => {
            "category" => "standard",
            "value" => series_plain(type_a.mean, type_a.guard_digits),
            "magnitude" => series_plain(type_a.standard_uncertainty,
                                        type_a.guard_digits),
            "unit" => type_a.mean.norm_text,
          },
        }
      end

      def at_result(series, index)
        EvaluationRequest.invalid! unless index.is_a?(String) ||
          index.is_a?(Integer)
        position = series.position_of(index)
        quantity = series.at(index)
        result = {
          "operation" => "at",
          "position" => position.to_s,
          "value" => quantity_wire(quantity, magnitude_text(quantity)),
        }
        result["axis_value"] = series.axis[position] if series.axis
        result
      end

      def propagate_result(series, request, digits, probability)
        EvaluationRequest.invalid! unless (1..12).cover?(digits)
        variable = request["variable"] || "x"
        EvaluationRequest.invalid! unless variable.is_a?(String) &&
          variable.match?(NAME)
        EvaluationRequest.invalid! unless request["expression"].is_a?(Hash)
        formula = EvaluationRequest.formula(request.fetch("expression"))
        type_a = series.type_a(guard_digits: digits)
        analysis = propagate_analysis(formula, variable, type_a, digits)
        variance = analysis[:variance]
        exact = Math::Evaluation::Series.exact_square_root(variance)
        standard_text = uncertainty_text(analysis, exact, digits)
        coverage = coverage(analysis, probability, digits, exact)
        result = {
          "operation" => "propagate",
          "variable" => variable,
          "estimate" => Math::Evaluation::Series.decimal_text(analysis[:estimate]),
          "variance" => Math::Evaluation::Series.decimal_text(variance),
          "standard_uncertainty" => standard_text,
          "standard_uncertainty_exact" => !exact.nil?,
          "degrees_of_freedom" => {
            "effective" => degrees_of_freedom_text(analysis),
            "status" => analysis[:degrees_of_freedom_status].to_s,
          },
          "method" => analysis[:method].to_s,
          "adequacy" => analysis[:adequacy].to_s,
          "coverage_factor" => coverage[:factor],
          "coverage_factor_source" => coverage[:source],
          "expanded_uncertainty" => coverage[:expanded],
          "guard_digits" => digits,
          "type_a" => type_a_wire(type_a),
        }
        result["coverage_probability"] = probability if probability
        result
      end

      def propagate_analysis(formula, variable, type_a, digits)
        Math::Evaluation::Gum.analyze(
          formula,
          estimates: { variable => type_a.mean.value },
          components: {
            variable => {
              variance: type_a.variance_of_mean,
              degrees_of_freedom: type_a.degrees_of_freedom,
            },
          },
          independent: true,
          order: 1,
          guard_digits: digits,
        )
      end

      def uncertainty_text(analysis, exact, digits)
        if exact
          Math::Evaluation::Series.decimal_text(exact)
        else
          Math::Evaluation::Gum.decimal_output(
            analysis[:standard_uncertainty].to_r, digits
          )
        end
      end

      def coverage(analysis, probability, digits, exact)
        return default_coverage(analysis, digits, exact) if probability.nil?

        result = Math::Evaluation::Statistics.coverage(
          standard_uncertainty: analysis[:standard_uncertainty],
          probability: probability,
          degrees_of_freedom: analysis[:effective_degrees_of_freedom],
          guard_digits: digits,
        )
        { factor: result[:coverage_factor],
          expanded: result[:expanded_uncertainty],
          source: "probability" }
      end

      def default_coverage(analysis, digits, exact)
        expanded = if exact
                     Math::Evaluation::Series.decimal_text(exact * 2)
                   else
                     Math::Evaluation::Gum.decimal_output(
                       analysis[:standard_uncertainty].to_r * 2, digits
                     )
                   end
        { factor: "2", expanded: expanded, source: "default" }
      end

      def degrees_of_freedom_text(analysis)
        value = analysis[:effective_degrees_of_freedom]
        value.nil? ? nil : Math::Evaluation::Series.decimal_text(value)
      end

      # -- wire encoding --------------------------------------------------

      def quantity_wire(quantity, text)
        Quantity.snapshot(quantity).merge(
          "unit" => quantity.norm_text,
          "magnitude" => text,
        )
      end

      def magnitude_text(quantity)
        Math::Evaluation::Series.decimal_text(quantity.value)
      end

      def decimal_text(value)
        Math::Evaluation::Series.decimal_text(value)
      end

      def series_plain(quantity, digits)
        Math::Evaluation::Series.plain_decimal(quantity.value, digits)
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
