# frozen_string_literal: true

module Plurimath
  module SemanticUnits
    # MathML 4 intent annotation for semantic units: adds the core property
    # intent=":unit" (W3C MathML 4 core intent properties, type
    # units-and-currency) to the element that holds the unit expression.
    module Mathml
      UNIT_INTENT = ":unit"

      module_function

      def annotate(input, type: nil, **mathml_options)
        formula = Mapper.coerce_formula(input, type)
        record = Mapper.record(formula)
        mathml = formula.to_mathml(**mathml_options)
        return mathml unless record["unit"]

        root = XmlNode.parse(mathml)
        element = unit_element(root, formula)
        return mathml unless element

        element["intent"] = UNIT_INTENT
        root.to_xml(indent: 2)
      end

      # The element holding the unit expression: the mrow marked arg="unit"
      # of a measurement result, or the unit mrow of a value-and-unit
      # formula. nil when no unit element is found.
      def unit_element(root, formula)
        marked = find_descendant(root) { |node| node["arg"] == "unit" }
        return marked if marked

        units = formula.value.grep(Math::Function::Unitsml)
        return nil unless units.length == 1

        children = root.nodes.grep(XmlNode)
        candidate = if formula.value.length == 1
                      children.first
                    elsif formula.value.length == 2 &&
                        formula.value.first.is_a?(Math::Number)
                      children.last
                    end
        candidate if candidate && candidate.name == "mrow"
      end

      def find_descendant(node, &block)
        node.nodes.each do |child|
          next unless child.is_a?(XmlNode)
          return child if yield(child)

          found = find_descendant(child, &block)
          return found if found
        end
        nil
      end
    end
  end
end
