# frozen_string_literal: true

module Plurimath
  module Semantic
    # Unit and dimension normalization for the `:units` profile, through the
    # UnitsML gem.
    #
    # A unit expression's canonical identity is its exact SI conversion
    # (factor and offset) together with its dimension vector and dimension
    # identity. Two unit expressions therefore resolve to the same identity
    # when they denote the same physical unit (`N` and `kg*m*s^-2`, `J` and
    # `N*m`, `Hz` and `s^-1`), while differently scaled units (`km` against
    # `m`) and affine units (`degC` against `K`) stay distinct.
    #
    # When UnitsML cannot produce a canonical conversion (for example a
    # fractional power such as `m^(1/2)`), the identity falls back to the
    # sorted unit/dimension term list of the parsed expression, and finally
    # to its source text. The prefix records which rule produced the identity,
    # so normalized and unnormalized expressions never collide.
    module Units
      module_function

      # Identity used when the profile does not declare unit normalization:
      # the source unit text, untouched.
      def raw_identity(node)
        "text:#{node.text}"
      end

      def identity(text)
        formula = ::Unitsml.parse(text)
        normalized_identity(formula) || terms_identity(formula, text)
      rescue ::Unitsml::Errors::BaseError, ArgumentError
        "text:#{text}"
      end

      def normalized_identity(formula)
        conversion = ::Unitsml::Conversion.to_canonical(formula)
        factor = conversion.factor
        offset = conversion.offset
        return nil unless exact_number?(factor) && exact_number?(offset)

        quantity = ::Unitsml::Quantity.new(value: 1, unit: formula)
        vector = quantity.dimension_vector
        return nil if vector.nil?

        dimensions = vector.sort_by { |key, _| key.to_s }.map do |key, power|
          "#{key}^#{exact_text(power)}"
        end.join(",")
        "normalized:dimension_expression=#{dimension_expression?(formula)};" \
          "dimension_id=#{quantity.dimension_id};" \
          "dimensions=#{dimensions};factor=#{exact_text(factor)};" \
          "offset=#{exact_text(offset)}"
      rescue ::Unitsml::Errors::BaseError, ArgumentError
        nil
      end

      def dimension_expression?(formula)
        found = false
        ::Unitsml::Compose::TermTree.each_leaf(formula) do |leaf|
          found = true if leaf.is_a?(::Unitsml::Dimension)
        end
        found
      end

      def terms_identity(formula, text)
        terms = []
        ::Unitsml::Compose::TermTree.each_leaf(formula) do |leaf|
          case leaf
          when ::Unitsml::Unit
            terms << unit_term(leaf)
          when ::Unitsml::Dimension
            terms << ["dimension", leaf.dimension_name.to_s,
                      exact_text(power_value(leaf))]
          end
        end
        "terms:#{terms.sort.map { |parts| parts.join(':') }.join(';')}"
      rescue StandardError
        "text:#{text}"
      end

      def unit_term(unit)
        record = unit.unit_instance
        id = record ? ::Unitsml::Utility.canonical_nist_id(record) : nil
        ["unit", (id || unit.unit_name).to_s, unit.prefix&.id.to_s,
         exact_text(power_value(unit))]
      end

      def power_value(node)
        power = node.power_numerator
        power = power.value while power.is_a?(::Unitsml::Fenced)
        return 0 if power.nil?

        Rational(power.raw_value.to_s)
      end

      def exact_number?(value)
        value.is_a?(Integer) || value.is_a?(Rational)
      end

      def exact_text(value)
        rational = value.to_r
        if rational.denominator == 1
          rational.numerator.to_s
        else
          "#{rational.numerator}/#{rational.denominator}"
        end
      end
    end
  end
end
