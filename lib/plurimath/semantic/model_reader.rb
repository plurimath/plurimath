# frozen_string_literal: true

module Plurimath
  module Semantic
    # Reads the canonical, non-presentation data of Plurimath model nodes.
    # Nothing here mutates a node.
    module ModelReader
      PARAMETERS = %i[
        parameter_one parameter_two parameter_three parameter_four
      ].freeze

      UNCERTAINTY_FIELDS = %i[
        value category magnitude coverage_factor coverage_probability lower
        upper interval_kind notation unit
      ].freeze

      module_function

      # Canonical glyph of a symbol node: the UnicodeMath glyph the node
      # renders. Generic `Symbols::Symbol` nodes read their (entity decoded)
      # value; typed symbol classes read a fresh instance, so aliases of one
      # glyph (e.g. Le and Leq, both ≤) share an identity and cross-notation
      # parses converge. An unbound OpenMath symbol keeps its CD identity.
      def symbol_glyph(node)
        return openmath_identity(node) if openmath_symbol?(node)

        if node.instance_of?(Math::Symbols::Symbol)
          normalize_glyph(node.value)
        else
          class_glyph(node.class)
        end
      end

      def openmath_symbol?(node)
        node.class.name.to_s.start_with?("Plurimath::Openmath::")
      end

      def class_glyph(klass)
        glyph =
          begin
            normalize_glyph(klass.new.to_unicodemath)
          rescue StandardError
            nil
          end
        return glyph unless glyph.nil? || glyph.empty?

        "class:#{klass.name}"
      end

      def openmath_identity(node)
        if node.class.name.to_s.end_with?("::Semantic")
          return "openmath-xml:#{node.value}"
        end

        base = node.cdbase
        prefix = base ? "#{base}:" : ""
        "openmath:#{prefix}#{node.cd}/#{node.value}"
      end

      def normalize_glyph(value)
        return "" if value.nil?

        Utility.html_entity_to_unicode(value.to_s)
      end

      def normalize_text(value)
        return "" if value.nil?

        Utility.html_entity_to_unicode(value.to_s)
      end

      def number_literal(node)
        value = node.value.to_s
        base = node.base
        base.nil? ? value : "#{value}@base#{base}"
      end

      def text_value(node)
        value = node.parameter_one
        normalize_text(value.is_a?(String) ? value : "")
      end

      def text_lang(node)
        node.respond_to?(:lang) ? node.lang : nil
      end

      # The content fields of a node, following the model composition rules
      # of Formula::ClassTree: formatting options, source text and render
      # caches are deliberately not read.
      def fields(node)
        if class_named?(node, "Plurimath::Math::Function::Table")
          %i[value open_paren close_paren]
        elsif class_named?(node, "Plurimath::Math::Function::Uncertainty")
          UNCERTAINTY_FIELDS
        else
          params = PARAMETERS.select { |field| node.respond_to?(field) }
          return params unless params.empty?
          return [:value] if node.respond_to?(:value)
          return [:text] if node.respond_to?(:text)

          []
        end
      end

      def class_named?(node, name)
        node.class.ancestors.any? { |ancestor| ancestor.name == name }
      end

      def unitsml_node?(node)
        class_named?(node, "Plurimath::Math::Function::Unitsml")
      end

      def intent_node?(node)
        class_named?(node, "Plurimath::Math::Function::Intent")
      end

      # A stable identifier for an unnamed model class: its name below
      # Plurimath::Math in snake case, e.g. "sin", "power_base",
      # "font_style_double_struck".
      def class_id(klass)
        name = klass.name.to_s
        name = name.delete_prefix("Plurimath::Math::Function::")
        name = name.delete_prefix("Plurimath::Math::Formula::")
        name = name.delete_prefix("Plurimath::Math::")
        name.gsub("::", "_").gsub(/([a-z0-9])([A-Z])/, '\1_\2').downcase
      end

      # Textual value of a field that may be a String, a symbol or a node.
      def glyph_value(value)
        case value
        when nil then ""
        when Math::Symbols::Symbol then symbol_glyph(value)
        when String then normalize_glyph(value)
        else value.to_s
        end
      end
    end
  end
end
