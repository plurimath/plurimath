# frozen_string_literal: true

module Plurimath
  module SemanticUnits
    # OpenMath XML annotations for a semantic-units record. Each component
    # is an OMOBJ string built only from symbols the pinned registry
    # verifies: arith1 times/power (official), SI_functions1 accessors,
    # SI_BaseUnits1/SI_NamedDerivedUnits1/SIUsed_* unit symbols,
    # SI_BaseQuantities base quantities, units_ops1/prefix with
    # units_siprefix1 or units_binaryprefix1, and the bundled pmquant
    # uncertainty constructors. A component whose symbols are unmapped, or
    # whose exponent is not an integer, is nil instead of a partial term.
    module OpenmathAnnotation
      SCHEMA = "plurimath.semantic-units.openmath/1"
      NS = "http://www.openmath.org/OpenMath"
      PMQUANT_CDBASE = "http://www.plurimath.org/cd"

      module_function

      def for(record)
        {
          "schema" => SCHEMA,
          "value" => omobj(literal(record["value"])),
          "unit" => omobj(unit_expression(record)),
          "dimension" => omobj(dimension_expression(record)),
          "uncertainty" => omobj(uncertainty_expression(record)),
        }
      end

      def omobj(body)
        return nil unless body

        %(<OMOBJ xmlns="#{NS}">#{body}</OMOBJ>)
      end

      def literal(text)
        return nil unless text.is_a?(String)
        return %(<OMI>#{text}</OMI>) if text.match?(/\A[+-]?\d+\z/)
        if text.match?(/\A[+-]?\d+\.\d+\z/)
          return %(<OMF dec="#{text}"/>)
        end

        nil
      end

      def oms(ref)
        %(<OMS cd="#{ref['cd']}" name="#{ref['name']}"/>)
      end

      def operator(name)
        Registry.openmath["operators"].fetch(name)
      end

      def product(expressions)
        return nil if expressions.empty?
        return expressions.first if expressions.length == 1

        %(<OMA>#{oms(operator('times'))}#{expressions.join}</OMA>)
      end

      def apply_power(expression, power)
        return expression if power.nil? || power == "1"
        return nil unless power.match?(/\A-?\d+\z/)

        %(<OMA>#{oms(operator('power'))}#{expression}<OMI>#{power}</OMI></OMA>)
      end

      def unit_expression(record)
        unit = record["unit"]
        return nil unless unit

        expressions = unit["terms"].map { |term| term_expression(term) }
        return nil if expressions.any?(&:nil?)

        product(expressions)
      end

      def term_expression(term)
        ref = term["openmath"]
        return nil unless ref

        expression = oms(ref)
        prefix = term["prefix"]
        if prefix
          prefix_ref = prefix["openmath"]
          return nil unless prefix_ref

          expression = "<OMA>#{oms(operator('prefix'))}" \
                       "#{oms(prefix_ref)}#{expression}</OMA>"
        end
        apply_power(expression, term["power"])
      end

      def dimension_expression(record)
        dimension = record["dimension"]
        return nil unless dimension

        vector = dimension["vector"]
        return nil if vector.nil?
        if vector.empty?
          return oms({ "cd" => "SI_BaseQuantities", "name" => "one" })
        end

        expressions = dimension["base_quantities"].map do |item|
          ref = item["openmath"]
          next nil unless ref

          apply_power(oms(ref), item["power"])
        end
        return nil if expressions.any?(&:nil?)

        product(expressions)
      end

      def uncertainty_expression(record)
        uncertainty = record["uncertainty"]
        return nil unless uncertainty

        ref = uncertainty["openmath"]
        return nil unless ref

        arguments = uncertainty_arguments(record, uncertainty)
        return nil if arguments.nil? || arguments.any?(&:nil?)

        head = %(<OMS cdbase="#{PMQUANT_CDBASE}" ) +
          %(cd="#{ref['cd']}" name="#{ref['name']}"/>)
        %(<OMA>#{head}#{arguments.join}</OMA>)
      end

      def uncertainty_arguments(record, uncertainty)
        value = literal(record["value"])
        case uncertainty["category"]
        when "standard"
          [value, literal(uncertainty["magnitude"])]
        when "expanded"
          expanded_arguments(value, uncertainty)
        when "coverage_interval"
          coverage_arguments(value, uncertainty)
        end
      end

      def expanded_arguments(value, uncertainty)
        arguments = [value, literal(uncertainty["magnitude"]),
                     literal(uncertainty["coverage_factor"])]
        if uncertainty["coverage_probability"]
          arguments << literal(uncertainty["coverage_probability"])
        end
        arguments
      end

      def coverage_arguments(value, uncertainty)
        arguments = [value, literal(uncertainty["lower"]),
                     literal(uncertainty["upper"])]
        if uncertainty["coverage_probability"]
          arguments << literal(uncertainty["coverage_probability"])
        end
        kind = uncertainty["interval_kind"]
        if kind
          openmath_kind = {
            "shortest" => "shortest",
            "probabilistically_symmetric" => "symmetric",
          }[kind]
          return nil unless openmath_kind

          arguments << "<OMSTR>#{openmath_kind}</OMSTR>"
        end
        arguments
      end
    end
  end
end
