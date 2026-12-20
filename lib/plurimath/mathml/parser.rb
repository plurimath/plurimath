# frozen_string_literal: true

Plurimath.load_mml

module Plurimath
  class Mathml
    class Parser
      attr_accessor :text

      def initialize(text)
        @text = text
      end

      def parse
        xml = Plurimath::Xml.expand_entities(text)
        # The model adapter recovers a tree from malformed input instead of
        # raising; parse strictly first so malformed XML is refused.
        Plurimath::Xml.context.parse(xml)
        mml_tree = Mml.parse(
          xml,
          version: 4,
          namespace_exist: namespace_exist?,
        )

        Mathml::Translator.new.mml_to_plurimath(mml_tree)
      end

      private

      def namespace_exist?
        text.split(">").first.include?(" xmlns=")
      end
    end
  end
end
