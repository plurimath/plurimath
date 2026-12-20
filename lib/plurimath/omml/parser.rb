# frozen_string_literal: true

Plurimath.load_mml
require "omml"
module Plurimath
  class Omml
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
        Translator.new.omml_to_plurimath(
          ::Omml.parse(xml),
        )
      end
    end
  end
end
