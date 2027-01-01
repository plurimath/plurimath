# frozen_string_literal: true

module Plurimath
  class Lean
    # Splits Lean source into tokens with offsets, line and column. Whitespace
    # and comments (-- line, nested /- -/ block) are dropped; a token records
    # whether it is the first on its source line so the parser can recognize
    # a declaration boundary after an opaque proof or definition body.
    class Lexer
      Token = Struct.new(
        :kind, :text, :start, :end_pos, :line, :column, :first_on_line,
        keyword_init: true
      )

      KEYWORDS = Plurimath.shareable(%w[
        theorem lemma def abbrev example axiom opaque instance structure
        inductive class import namespace section end open variable universe
        set_option where fun forall exists by private protected noncomputable
        unsafe partial
      ].freeze)

      MULTI_SYMBOLS = Plurimath.shareable(%w[
        <-> {{ }} := => -> <- /\ \/ <= >= != :: ..
      ].freeze)
      SINGLE_SYMBOLS = Plurimath.shareable(
        "∀∃λ∧∨¬→↔≤≥≠×⟨⟩∣∈⦃⦄+-*/^=<>:,.(){}[]|@!#?;'".chars.freeze,
      )
      NEWLINES = Plurimath.shareable(["\n", "\r"].freeze)
      WHITESPACE = Plurimath.shareable([" ", "\t", "\f"].freeze)
      EXPONENTS = Plurimath.shareable(%w[e E].freeze)
      SIGNS = Plurimath.shareable(%w[+ -].freeze)

      def initialize(text)
        @text = text.to_s
        @chars = @text.chars
        @index = 0
        @line = 1
        @column = 0
        @line_has_token = false
      end

      def tokenize
        tokens = []
        until eof?
          if newline?(current)
            advance_newline
          elsif whitespace?(current)
            advance
          elsif comment_start?
            skip_comment
          else
            tokens << next_token
          end
        end
        tokens << Token.new(kind: :eof, text: "", start: @index, end_pos: @index,
                            line: @line, column: @column, first_on_line: true)
      end

      private

      def eof?
        @index >= @chars.length
      end

      def current
        @chars[@index]
      end

      def peek(offset = 1)
        @chars[@index + offset]
      end

      def newline?(char)
        NEWLINES.include?(char)
      end

      def whitespace?(char)
        WHITESPACE.include?(char)
      end

      def advance
        @index += 1
        @column += 1
      end

      def advance_newline
        if current == "\r" && peek == "\n"
          @index += 1
        end
        @index += 1
        @line += 1
        @column = 0
        @line_has_token = false
      end

      def comment_start?
        (current == "-" && peek == "-") || (current == "/" && peek == "-")
      end

      def skip_comment
        if current == "-"
          advance
          advance
          advance until eof? || newline?(current)
        else
          skip_block_comment
        end
      end

      def skip_block_comment
        depth = 0
        until eof?
          if current == "/" && peek == "-"
            depth += 1
            advance
            advance
          elsif current == "-" && peek == "/"
            depth -= 1
            advance
            advance
            break if depth.zero?
          elsif newline?(current)
            advance_newline
          else
            advance
          end
        end
        error("unterminated block comment") unless depth.zero?
      end

      def next_token
        start = @index
        first_on_line = !@line_has_token
        line = @line
        column = @column
        token = if identifier_start?(current)
                  read_identifier
                elsif digit?(current)
                  read_number
                elsif current == '"'
                  read_string
                elsif current == "'" && char_literal?
                  read_char
                else
                  read_symbol
                end
        token.start = start
        token.end_pos = @index
        token.line = line
        token.column = column
        token.first_on_line = first_on_line
        @line_has_token = true
        token
      end

      def identifier_start?(char)
        char&.match?(/[\p{L}_]/)
      end

      def identifier_part?(char)
        char&.match?(/[\p{L}\p{N}_'!?]/)
      end

      def read_identifier
        start = @index
        advance
        loop do
          if identifier_part?(current) ||
              (current == "." && identifier_start?(peek))
            advance
          else
            break
          end
        end
        text = @chars[start...@index].join
        kind = KEYWORDS.include?(text) ? :keyword : :ident
        Token.new(kind: kind, text: text)
      end

      def digit?(char)
        char&.match?(/\d/)
      end

      def read_number
        start = @index
        advance while digit?(current)
        if current == "." && digit?(peek)
          advance
          advance while digit?(current)
        end
        if EXPONENTS.include?(current) &&
            (digit?(peek) || (SIGNS.include?(peek) && digit?(peek(2))))
          advance
          advance if SIGNS.include?(current)
          advance while digit?(current)
        end
        Token.new(kind: :number, text: @chars[start...@index].join)
      end

      def read_string
        start = @index
        advance
        until eof? || current == '"'
          if current == "\\"
            advance
          end
          advance
        end
        error("unterminated string literal") if eof?
        advance
        Token.new(kind: :string, text: @chars[start...@index].join)
      end

      def char_literal?
        return false unless peek

        if peek == "\\"
          return @chars[@index + 3] == "'"
        end

        @chars[@index + 2] == "'"
      end

      def read_char
        start = @index
        advance
        advance if current == "\\"
        advance
        error("unterminated character literal") unless current == "'"
        advance
        Token.new(kind: :char, text: @chars[start...@index].join)
      end

      def read_symbol
        multi = MULTI_SYMBOLS.find do |symbol|
          @chars[@index, symbol.length].join == symbol
        end
        if multi
          multi.length.times { advance }
          return Token.new(kind: :symbol, text: multi)
        end
        if SINGLE_SYMBOLS.include?(current)
          text = current
          advance
          return Token.new(kind: :symbol, text: text)
        end
        error("unexpected character #{current.inspect}")
      end

      def error(detail)
        raise ParseError.new(@text, detail, char_offset: @index)
      end
    end
  end
end
