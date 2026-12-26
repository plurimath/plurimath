# frozen_string_literal: true

Plurimath.load_mml

module Plurimath
  class Mathml
    class Parser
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
        Plurimath::Xml.context.parse(xml)
        mml_tree = Mml.parse(
          xml,
          version: 4,
          namespace_exist: namespace_exist?,
        )

        Mathml::Translator.new.mml_to_plurimath(mml_tree)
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
