# frozen_string_literal: true

module Plurimath
  class Metamath
    # Splits a Metamath database into whitespace-separated tokens, dropping
    # $( ... $) comments.
    class Tokenizer
      def initialize(text)
        @text = text.to_s
      end

      def tokens
        result = []
        index = 0
        length = @text.length
        while index < length
          if whitespace?(@text[index])
            index += 1
          elsif @text[index, 2] == "$("
            index = skip_comment(index)
          else
            finish = index
            finish += 1 while finish < length && !whitespace?(@text[finish])
            result << @text[index...finish]
            index = finish
          end
        end
        result
      end

      private

      def whitespace?(char)
        char.match?(/\s/)
      end

      def skip_comment(index)
        finish = @text.index("$)", index + 2)
        raise ParseError.new(@text, "unterminated comment", char_offset: index) unless finish

        finish + 2
      end
    end
  end
end
