# frozen_string_literal: true

module Plurimath
  # XML element builders shared across every serializer (MathML and OMML),
  # extracted from Plurimath::Utility (macro refactor): Moxml elements in
  # the Plurimath::Xml layer.
  class XmlHelper
    class << self
      def xml_element(node, attributes: [], namespace: "")
        namespace = "#{namespace}:" unless namespace.empty?

        element = Plurimath::XmlNode.new("#{namespace}#{node}")
        element.set_attr(attributes)
        element
      end

      def rpr_element(wi_tag: false)
        rpr_element = xml_element("rPr", namespace: "w")
        attributes = { "w:ascii": "Cambria Math", "w:hAnsi": "Cambria Math" }
        rpr_element << xml_element(
          "rFonts",
          namespace: "w",
          attributes: attributes,
        )
        rpr_element << xml_element("i", namespace: "w") if wi_tag
        rpr_element
      end

      def update_nodes(element, nodes)
        nodes&.each do |node|
          next update_nodes(element, node) if node.is_a?(Array)

          element << node unless node.nil?
        end
        element
      end

      def pr_element(main_tag, wi_tag = false, namespace: "")
        tag_name = "#{main_tag}Pr"
        xml_element(
          tag_name,
          namespace: namespace,
        ) << rpr_element(wi_tag: wi_tag)
      end
    end
  end
end
