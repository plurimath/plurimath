# frozen_string_literal: true

module Plurimath
  class Typst
    # Splits Typst math source into tokens following Typst's own math lexer
    # (typst-syntax lexer.rs): identifiers and field accesses, single-letter
    # variables, numbers, strings, escapes, shorthands, delimiters, primes
    # and math operators. Whitespace and comments are trivia; each token
    # records whether trivia preceded it, which primes and implicit calls
    # need.
    class Lexer
      Token = Struct.new(:type, :text, :value, :start, :finish, :space_before,
                         keyword_init: true)

      SHORTHANDS = Constants::SHORTHANDS
      SHORTHAND_KEYS = Constants::SHORTHAND_KEYS
      OPEN_DELIMITERS = Constants::OPEN_DELIMITERS
      CLOSE_DELIMITERS = Constants::CLOSE_DELIMITERS

      ID_START = /\A\p{L}\z/
      ID_CONTINUE = /\A[\p{L}\p{N}\p{M}]\z/
      CODE_ID_START = /\A[\p{L}_]\z/
      CODE_ID_CONTINUE = /[\p{L}\p{N}\p{M}_-]/

      def initialize(content, source:, base_char: 0)
        @content = content
        @chars = content.chars
        @source = source
        @base_char = base_char
        @pos = 0
        @space = false
      end

      def tokenize
        tokens = []
        loop do
          skip_trivia
          break if @pos >= @chars.length

          tokens << next_token
        end
        tokens << Token.new(type: :eof, text: "", value: nil,
                            start: absolute(@pos), finish: absolute(@pos),
                            space_before: @space)
        tokens
      end

      private

      def absolute(relative)
        @base_char + relative
      end

      def current
        @chars[@pos]
      end

      def peek_char(offset = 1)
        @chars[@pos + offset]
      end

      def rest_from(pos = @pos)
        @chars[pos..].to_a.join
      end

      def skip_trivia
        loop do
          if current&.match?(/\s/)
            @pos += 1
            @space = true
          elsif rest_starts_with?("//")
            @pos += 2
            @pos += 1 while current && current != "\n"
            @space = true
          elsif rest_starts_with?("/*")
            skip_block_comment
            @space = true
          else
            break
          end
        end
      end

      def skip_block_comment
        start_pos = @pos
        @pos += 2
        depth = 1
        while depth.positive? && @pos < @chars.length
          if rest_starts_with?("/*")
            depth += 1
            @pos += 2
          elsif rest_starts_with?("*/")
            depth -= 1
            @pos += 2
          else
            @pos += 1
          end
        end
        return if depth.zero?

        error("unterminated block comment", start_pos, "unterminated-comment")
      end

      def rest_starts_with?(string)
        @chars[@pos, string.length].join == string
      end

      def next_token
        start = @pos
        space = @space
        @space = false
        char = current
        token = dispatch(start, char)
        token.space_before = space
        token
      end

      def dispatch(start, char)
        return lex_backslash(start) if char == "\\"
        return lex_string(start) if char == '"'

        token = lex_special(start, char)
        return token if token

        shorthand = lex_shorthand(start)
        return shorthand if shorthand

        return lex_delimiter(start, char) if delimiter?(char)
        return lex_number(start) if char.match?(/[0-9]/)

        lex_word_or_symbol(start, char)
      end

      def lex_special(start, char)
        case char
        when "," then token(:comma, start)
        when ";" then token(:semicolon, start)
        when "#" then lex_code(start)
        when "_" then token(:underscore, start)
        when "/" then token(:slash, start)
        when "^" then token(:hat, start)
        when "&" then token(:align, start)
        when "'" then lex_primes(start)
        when "$" then error("unexpected `$` in math", start, "unexpected-delimiter")
        when "√", "∛", "∜" then token(:root, start)
        end
      end

      def lex_shorthand(start)
        text_rest = rest_from(start)
        key = SHORTHAND_KEYS.find { |candidate| text_rest.start_with?(candidate) }
        return unless key

        @pos = start + key.length
        char = SHORTHANDS.fetch(key)
        if key == "[|"
          Token.new(type: :open_delim, text: char, value: char,
                    start: absolute(start), finish: absolute(@pos), space_before: false)
        elsif key == "|]"
          Token.new(type: :close_delim, text: char, value: char,
                    start: absolute(start), finish: absolute(@pos), space_before: false)
        else
          Token.new(type: :shorthand, text: key, value: char,
                    start: absolute(start), finish: absolute(@pos), space_before: false)
        end
      end

      def delimiter?(char)
        OPEN_DELIMITERS.key?(char) || CLOSE_DELIMITERS.key?(char)
      end

      def lex_delimiter(start, char)
        @pos += 1
        type = OPEN_DELIMITERS.key?(char) ? :open_delim : :close_delim
        Token.new(type: type, text: char, value: char,
                  start: absolute(start), finish: absolute(@pos), space_before: false)
      end

      def lex_primes(start)
        @pos += 1
        @pos += 1 while current == "'"
        Token.new(type: :primes, text: @chars[start...@pos].join,
                  value: @pos - start, start: absolute(start),
                  finish: absolute(@pos), space_before: false)
      end

      def lex_number(start)
        while current&.match?(/[0-9]/)
          @pos += 1
        end
        if current == "." && peek_char&.match?(/[0-9]/)
          @pos += 1
          @pos += 1 while current&.match?(/[0-9]/)
        end
        text = @chars[start...@pos].join
        Token.new(type: :number, text: text, value: text,
                  start: absolute(start), finish: absolute(@pos), space_before: false)
      end

      def lex_word_or_symbol(start, char)
        if char.match?(ID_START)
          lex_identifier(start)
        else
          @pos += 1
          Token.new(type: :symbol, text: char, value: char,
                    start: absolute(start), finish: absolute(@pos), space_before: false)
        end
      end

      # A single grapheme is a MathLetter; more is a MathIdent, which also
      # absorbs dot-separated field accesses (arrow.r, dot.double).
      def lex_identifier(start)
        @pos += 1
        @pos += 1 while current&.match?(ID_CONTINUE)
        if @pos - start == 1
          char = @chars[start]
          return Token.new(type: :letter, text: char, value: char,
                           start: absolute(start), finish: absolute(@pos), space_before: false)
        end

        while current == "." && peek_char&.match?(ID_START)
          @pos += 2
          @pos += 1 while current&.match?(ID_CONTINUE)
        end
        text = @chars[start...@pos].join
        Token.new(type: :ident, text: text, value: text,
                  start: absolute(start), finish: absolute(@pos), space_before: false)
      end

      def lex_backslash(start)
        @pos += 1
        if @pos >= @chars.length || @chars[@pos].match?(/\s/)
          return Token.new(type: :linebreak, text: "\\", value: "\\",
                           start: absolute(start), finish: absolute(@pos),
                           space_before: false)
        end

        if rest_starts_with?("u{")
          return lex_unicode_escape(start)
        end

        char = @chars[@pos]
        @pos += 1
        Token.new(type: :escape, text: @chars[start...@pos].join, value: char,
                  start: absolute(start), finish: absolute(@pos), space_before: false)
      end

      def lex_unicode_escape(start)
        close = @pos + 2
        close += 1 while close < @chars.length && @chars[close] != "}"
        unless close < @chars.length
          return error("unclosed Unicode escape sequence", start, "invalid-escape")
        end

        hex = @chars[(@pos + 2)...close].join
        codepoint = Integer(hex, 16, exception: false)
        char = codepoint && codepoint <= 0x10FFFF && valid_codepoint?(codepoint) ? [codepoint].pack("U") : nil
        unless char
          return error("invalid Unicode codepoint: #{hex}", start, "invalid-escape")
        end

        @pos = close + 1
        Token.new(type: :escape, text: @chars[start...@pos].join, value: char,
                  start: absolute(start), finish: absolute(@pos), space_before: false)
      end

      def valid_codepoint?(codepoint)
        !(0xD800..0xDFFF).cover?(codepoint)
      end

      def lex_string(start)
        @pos += 1
        value = +""
        until @pos >= @chars.length
          char = @chars[@pos]
          if char == '"'
            @pos += 1
            return Token.new(type: :string, text: @chars[start...@pos].join,
                             value: value, start: absolute(start),
                             finish: absolute(@pos), space_before: false)
          elsif char == "\\"
            value << lex_string_escape
          else
            value << char
            @pos += 1
          end
        end
        error("unterminated string", start, "unterminated-string")
      end

      def lex_string_escape
        @pos += 1
        escape_start = @pos - 1
        char = @chars[@pos]
        if char.nil?
          return error("unterminated string escape", escape_start, "invalid-escape")
        end

        case char
        when '"' then advance_escape('"')
        when "\\" then advance_escape("\\")
        when "n" then advance_escape("\n")
        when "r" then advance_escape("\r")
        when "t" then advance_escape("\t")
        when "u"
          lex_string_unicode_escape(escape_start)
        else
          error("unknown escape sequence: \\#{char}", escape_start, "invalid-escape")
        end
      end

      def advance_escape(value)
        @pos += 1
        value
      end

      def lex_string_unicode_escape(escape_start)
        unless peek_char == "{"
          return error("invalid Unicode escape sequence", escape_start, "invalid-escape")
        end

        @pos += 2
        close = @pos
        close += 1 while close < @chars.length && @chars[close] != "}"
        unless close < @chars.length
          return error("unclosed Unicode escape sequence", escape_start, "invalid-escape")
        end

        hex = @chars[@pos...close].join
        codepoint = Integer(hex, 16, exception: false)
        unless codepoint && codepoint <= 0x10FFFF && valid_codepoint?(codepoint)
          return error("invalid Unicode codepoint: #{hex}", escape_start, "invalid-escape")
        end

        @pos = close + 1
        [codepoint].pack("U")
      end

      # An embedded code expression (#...). Only a named-argument value
      # uses one (#none, #50%, #(1, 2)); the parser refuses it elsewhere.
      def lex_code(start)
        @pos += 1
        if @pos >= @chars.length || @chars[@pos].match?(/\s/)
          return error("expected expression after `#`", start, "invalid-code")
        end

        consume_code_expression
        Token.new(type: :code, text: @chars[start...@pos].join,
                  value: @chars[start...@pos].join,
                  start: absolute(start), finish: absolute(@pos), space_before: false)
      end

      def consume_code_expression
        char = @chars[@pos]
        case char
        when '"'
          saved = @space
          lex_string(@pos)
          @space = saved
        when "("
          consume_balanced_parens
        when /[0-9]/
          @pos += 1 while current&.match?(/[0-9.]/)
          @pos += 1 while current&.match?(/[a-zA-Z%]/)
        else
          if char.match?(CODE_ID_START)
            consume_code_identifier
            consume_balanced_parens if current == "("
          else
            @pos += 1
          end
        end
      end

      def consume_code_identifier
        @pos += 1
        @pos += 1 while current&.match?(CODE_ID_CONTINUE)
        while current == "." && peek_char&.match?(CODE_ID_START)
          @pos += 1
          @pos += 1
          @pos += 1 while current&.match?(CODE_ID_CONTINUE)
        end
      end

      def consume_balanced_parens
        start = @pos
        depth = 0
        while @pos < @chars.length
          char = @chars[@pos]
          case char
          when "(" then depth += 1
          when ")" then depth -= 1
          when '"'
            lex_string(@pos)
            next
          end
          @pos += 1
          return if depth.zero?
        end
        error("unclosed code expression", start, "invalid-code")
      end

      def token(type, start)
        @pos += 1
        char = @chars[start]
        Token.new(type: type, text: char, value: char,
                  start: absolute(start), finish: absolute(@pos), space_before: false)
      end

      def error(message, relative_offset, category)
        raise ParseError.new(message, source: @source,
                                      char_offset: absolute(relative_offset),
                                      category: category)
      end
    end
  end
end
