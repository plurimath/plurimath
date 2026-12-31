# frozen_string_literal: true

module Plurimath
  class Typst
    # A refusal of the Typst lexer or parser: +byte_offset+ and +char_offset+
    # point at the offending character in the original input, +category+
    # names the refusal.
    class ParseError < Plurimath::Error
      attr_reader :byte_offset, :char_offset, :category

      def initialize(message, source: nil, char_offset: nil, category: nil)
        @char_offset = char_offset
        @byte_offset = byte_offset_for(source, char_offset)
        @category = category
        super(message)
      end

      private

      def byte_offset_for(source, char_offset)
        return if source.nil? || char_offset.nil?

        source[0, char_offset].to_s.bytesize
      end
    end
  end
end
