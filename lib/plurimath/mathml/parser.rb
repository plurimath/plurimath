# frozen_string_literal: true

Plurimath.load_mml

module Plurimath
  class Mathml
    class Parser
      ANNOTATION_ELEMENTS = %w[annotation annotation-xml].freeze

      # A MathML string, or an Mml model (the Mml::V4::Math tree this parser
      # builds, or a host's own MathML model such as an Mml::V3::Math): a
      # model is translated directly, without the XML round trip.
      attr_accessor :text

      def initialize(text)
        @text = text
      end

      def parse
        return translate_model(text) unless text.is_a?(String)

        xml = Plurimath::Xml.expand_entities(text)
        # The model adapter recovers a tree from malformed input instead of
        # raising; parse strictly first so malformed XML is refused.
        document = Plurimath::Xml.context.parse(xml)
        mml_tree = Mml.parse(
          xml,
          version: 4,
          namespace_exist: namespace_exist?,
        )

        Mathml::Translator.new(annotations: annotation_groups(document))
          .mml_to_plurimath(mml_tree)
      end

      # The <annotation>/<annotation-xml> children of each <semantics> in
      # document order, captured from the source XML: the mml annotation
      # model keeps MathML content, but foreign markup (an OpenMath <OMA>
      # inside application/openmath+xml) is not part of its content model,
      # so the semantic round-trip reads the annotation from the source.
      def annotation_groups(document)
        groups = []
        root = document.respond_to?(:root) ? document.root : nil
        walk_annotation_groups(root, groups) if root
        groups
      end

      def walk_annotation_groups(element, groups)
        return unless element.is_a?(Moxml::Element)

        if element.name == "semantics"
          annotations = element.children.select do |child|
            child.is_a?(Moxml::Element) &&
              ANNOTATION_ELEMENTS.include?(child.name)
          end
          groups << annotations.map { |node| capture_annotation(node) } unless annotations.empty?
          element.children.each do |child|
            next unless child.is_a?(Moxml::Element)
            next if ANNOTATION_ELEMENTS.include?(child.name)

            walk_annotation_groups(child, groups)
          end
          return
        end

        element.children.each do |child|
          walk_annotation_groups(child, groups) if child.is_a?(Moxml::Element)
        end
      end

      def capture_annotation(element)
        attributes = element.attribute_pairs.to_h
        inner = if element.name == "annotation-xml"
                  element.children.map do |child|
                    if child.is_a?(Moxml::Element)
                      child.to_xml(indent: 0, expand_empty: false)
                    else
                      child.text
                    end
                  end.join
                end
        { "tag" => element.name, "attributes" => attributes,
          "content_xml" => inner }
      end

      private

      def translate_model(model)
        unless model.is_a?(Mml::Base::Math)
          raise ArgumentError,
                "expected a MathML string or an Mml::Math model, got #{model.class}"
        end

        Mathml::Translator.new.mml_to_plurimath(model)
      end

      def namespace_exist?
        text.split(">").first.include?(" xmlns=")
      end
    end
  end
end
