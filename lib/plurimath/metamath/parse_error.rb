# frozen_string_literal: true

module Plurimath
  class Metamath
    # A Metamath statement parse refusal with the offending character offset.
    class ParseError < Math::ParseError
      attr_reader :detail

      def initialize(text, detail = nil, char_offset: nil)
        @detail = detail
        super(text, :metamath, char_offset: char_offset)
      end

      def parsing_message
        [super, ("[plurimath] #{@detail}" if @detail)].compact.join("\n")
      end
    end
  end
end
