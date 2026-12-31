# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Semantics < BinaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "A presentation expression paired with its semantic annotations."
        REFERENCE = "https://developer.mozilla.org/en-US/docs/Web/MathML/Reference/Element/semantics"
        EXAMPLE = -> { new(sym("x"), [{ "annotation-xml": [sym("x")] }]) }
        CATALOG_FORMAT_LIMITATIONS = {
          asciimath: {
            status: :limited,
            notes: ["Semantic annotations are omitted; only the presentation expression is emitted."],
          },
          latexmath: {
            status: :limited,
            notes: ["Semantic annotations are omitted; only the presentation expression is emitted."],
          },
          omml: {
            status: :limited,
            notes: ["Semantic annotations are omitted; only the presentation expression is emitted."],
          },
        }.freeze
        # --- end catalog documentation ---

        node_fields :parameter_one, :parameter_two,
                    scalars: { hide_function_name: :boolean },
                    values: %i[annotation_meta]

        def initialize(parameter_one = nil, parameter_two = nil,
                       annotation_meta = nil)
          super(parameter_one, parameter_two)
          @annotation_meta = annotation_meta unless annotation_meta.nil?
        end

        def ==(object)
          super && object.annotation_meta == annotation_meta
        end

        # One annotation of parameter_two, which holds them as
        # { tag => [nodes] } hashes. It exists only so that lutaml can
        # map the annotations; writers keep reading the hashes.
        class Annotation < Core
          node_fields :content, collections: %i[content], symbols: %i[tag]

          def ==(other)
            other.is_a?(Annotation) && other.tag == tag && other.content == content
          end
        end

        # parameter_two holds annotation hashes rather than nodes, so its
        # list view goes through Annotation nodes.
        def __parameter_two_nodes
          return unless parameter_two.is_a?(::Array) && !parameter_two.empty? &&
            parameter_two.all?(::Hash)

          parameter_two.flat_map do |hash|
            hash.map do |tag, content|
              Annotation.new.tap do |annotation|
                annotation.tag = tag
                annotation.content = content
              end
            end
          end
        end

        def __parameter_two_nodes=(value)
          return unless value.is_a?(::Array) && !value.empty?

          @parameter_two = value.map do |item|
            item.is_a?(Annotation) ? { item.tag => item.content } : item
          end
        end

        FUNCTION = {
          name: "semantics",
          first_value: "first argument",
          second_value: "second argument",
        }.freeze

        def to_mathml_without_math_tag(intent, options:)
          first_value = parameter_one&.to_mathml_without_math_tag(intent,
                                                                  options: options)
          XmlHelper.update_nodes(
            XmlHelper.xml_element("semantics"),
            other_tags(parameter_two, intent, options: options, metas: annotation_meta)
              .insert(0, first_value),
          )
        end

        # The structured annotations: one hash per parameter_two entry
        # carrying the tag, the preserved attributes (encoding, cd, name,
        # definitionURL, src), the content nodes and, for annotation-xml,
        # the preserved inner XML.
        def annotations
          metas = Array(annotation_meta)
          Array(parameter_two).each_with_index.map do |hash, index|
            tag, content = hash.first
            meta = metas[index] || {}
            {
              tag: tag.to_s,
              attributes: meta.except("content_xml"),
              content: content,
              xml: meta["content_xml"],
            }
          end
        end

        # The annotation-xml entry whose encoding matches (case-insensitive
        # prefix), or nil.
        def annotation_xml(encoding: nil)
          annotations.find do |annotation|
            next false unless annotation[:tag] == "annotation-xml"

            encoding.nil? ||
              annotation[:attributes]["encoding"].to_s
                .downcase.start_with?(encoding.downcase)
          end
        end

        def openmath_annotation
          annotation_xml(encoding: "application/openmath+xml")
        end

        def content_annotation
          annotation_xml(encoding: "MathML-Content") ||
            annotation_xml(encoding: "application/mathml-content+xml")
        end

        # Whether the semantics carries a mathmlkeys contentequiv key
        # (cd/name attributes or a definitionURL naming contentequiv).
        def contentequiv?
          annotations.any? do |annotation|
            attributes = annotation[:attributes]
            (attributes["cd"] == "mathmlkeys" &&
              attributes["name"] == "contentequiv") ||
              attributes["definitionURL"].to_s.end_with?("#contentequiv")
          end
        end

        # The OpenMath object of the application/openmath+xml annotation,
        # or nil when there is none. A bare OpenMath object (the MathML
        # examples put <OMA> inside the annotation) is wrapped in OMOBJ.
        def openmath_annotation_object(version: 2)
          annotation = openmath_annotation
          return unless annotation

          xml = annotation_xml_source(annotation)
          return if xml.nil? || xml.strip.empty?

          document = if xml.strip.start_with?("<OMOBJ")
                       xml
                     else
                       %(<OMOBJ xmlns="http://www.openmath.org/OpenMath">#{xml}</OMOBJ>)
                     end
          object = ::Openmath.parse(document, version: version)
          ::Openmath.validate!(object.to_xml(indent: 0), version: version)
          object
        rescue StandardError => e
          raise Plurimath::Openmath::UnsupportedError.new(e.message, :openmath)
        end

        # The OpenMath object of the MathML-Content annotation, parsed
        # through the openmath gem's Content MathML reader, or nil.
        def content_annotation_object(version: 2)
          annotation = content_annotation
          return unless annotation

          xml = annotation_xml_source(annotation)
          return if xml.nil? || xml.strip.empty?

          ::Openmath::ContentMathML.parse(xml, version: version)
        rescue StandardError => e
          raise Plurimath::Openmath::UnsupportedError.new(e.message, :content_mathml)
        end

        # The semantic object: the OpenMath annotation when present, else
        # the Content MathML annotation.
        def semantic_object(version: 2)
          openmath_annotation_object(version: version) ||
            content_annotation_object(version: version)
        end

        # The OpenMath XML of the semantic annotation (application/
        # openmath+xml or MathML-Content), or nil when the semantics carries
        # neither (the presentation child is then the meaning).
        def to_openmath(version: 2)
          object = semantic_object(version: version)
          return unless object

          object.version = "#{version}.0" if object.respond_to?(:version=)
          object.to_xml(indent: 0)
        end

        # The strict Content MathML of the semantic annotation, or nil.
        def to_content_mathml(version: 2)
          object = semantic_object(version: version)
          return unless object

          ::Openmath::ContentMathML.generate(object, version: version)
        rescue StandardError => e
          raise Plurimath::Openmath::UnsupportedError.new(e.message, :content_mathml)
        end

        def to_latex(options:)
          parameter_one&.to_latex(options: options)
        end

        def to_asciimath(options:)
          parameter_one&.to_asciimath(options: options)
        end

        def to_omml_without_math_tag(display_style, options:)
          Array(parameter_one.insert_t_tag(display_style, options: options))
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          if obj.value_exist?
            semantics = self.class.new(Utility.filter_values(obj.value),
                                       parameter_two)
            self.parameter_two = nil
            obj.update(semantics)
          end
        end

        protected

        def other_tags(array, intent, options:, metas: nil)
          contented = []
          Array(array).each_with_index do |hash, index|
            meta = Array(metas)[index] || {}
            hash.each do |tag, content|
              attributes = meta.except("content_xml")
              tag_element = XmlHelper.xml_element(tag&.to_s,
                                                  attributes: attributes)
              xml = meta["content_xml"]
              appended = if xml && !xml.strip.empty?
                           append_xml_content(tag_element, xml)
                         else
                           XmlHelper.update_nodes(
                             tag_element,
                             content&.map do |object|
                               object&.to_mathml_without_math_tag(
                                 intent, options: options
                               )
                             end,
                           )
                         end
              contented << appended
            end
          end
          contented
        end

        # Re-parses the preserved annotation-xml inner XML and appends its
        # children, so structured annotation content round-trips intact.
        def append_xml_content(element, xml)
          wrapper = Plurimath::XmlNode.parse("<wrap>#{xml}</wrap>")
          wrapper.nodes.each { |child| element << child }
          element
        end

        def annotation_xml_source(annotation)
          annotation[:xml] || Array(annotation[:content]).map do |node|
            node.respond_to?(:value) ? node.value.to_s : node.to_s
          end.join
        end
      end
    end
  end
end
