# frozen_string_literal: true

module Plurimath
  class Lean
    # A Lean parse refusal with the offending character offset. Subclasses
    # Math::ParseError so Math.parse re-raises it unchanged, like the other
    # notation-specific parse errors.
    class ParseError < Math::ParseError
      attr_reader :detail

      def initialize(text, detail = nil, char_offset: nil)
        @detail = detail
        super(text, :lean, char_offset: char_offset)
      end

      def parsing_message
        [super, ("[plurimath] #{@detail}" if @detail)].compact.join("\n")
      end
    end
  end
end
