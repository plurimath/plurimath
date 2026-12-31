# frozen_string_literal: true

module Plurimath
  module Accessibility
    # Deterministic local braille generator. It emits a documented linear
    # subset of Unicode Braille Patterns (U+2800..U+28FF): Grade 1 letters
    # and digits, dot-5 prefixed operators, and construct indicators modeled
    # on Nemeth/UEB conventions. This is a fallback, not a certified Nemeth
    # or UEB technical translator; see docs/accessibility.adoc for the sign
    # tables and limits, and use engine: :mathcat for certified braille.
    class LocalBraille < LocalRenderer
      BRAILLE_BASE = 0x2800

      def self.cell(*dots)
        (BRAILLE_BASE + dots.sum { |dot| 1 << (dot - 1) })
          .chr(Encoding::UTF_8).freeze
      end

      LETTERS = {
        "a" => cell(1), "b" => cell(1, 2), "c" => cell(1, 4),
        "d" => cell(1, 4, 5), "e" => cell(1, 5), "f" => cell(1, 2, 4),
        "g" => cell(1, 2, 4, 5), "h" => cell(1, 2, 5), "i" => cell(2, 4),
        "j" => cell(2, 4, 5), "k" => cell(1, 3), "l" => cell(1, 2, 3),
        "m" => cell(1, 3, 4), "n" => cell(1, 3, 4, 5), "o" => cell(1, 3, 5),
        "p" => cell(1, 2, 3, 4), "q" => cell(1, 2, 3, 4, 5),
        "r" => cell(1, 2, 3, 5), "s" => cell(2, 3, 4),
        "t" => cell(2, 3, 4, 5), "u" => cell(1, 3, 6),
        "v" => cell(1, 2, 3, 6), "w" => cell(2, 4, 5, 6),
        "x" => cell(1, 3, 4, 6), "y" => cell(1, 3, 4, 5, 6),
        "z" => cell(1, 3, 5, 6)
      }.freeze

      DIGIT_CELLS = {
        "1" => LETTERS.fetch("a"), "2" => LETTERS.fetch("b"),
        "3" => LETTERS.fetch("c"), "4" => LETTERS.fetch("d"),
        "5" => LETTERS.fetch("e"), "6" => LETTERS.fetch("f"),
        "7" => LETTERS.fetch("g"), "8" => LETTERS.fetch("h"),
        "9" => LETTERS.fetch("i"), "0" => LETTERS.fetch("j")
      }.freeze

      CAPITAL = cell(6)
      NUMBER_SIGN = cell(3, 4, 5, 6)
      DECIMAL_POINT = cell(4, 6)
      SUPERSCRIPT = cell(4, 5)
      SUBSCRIPT = cell(5, 6)
      BASELINE = cell(5)
      FRACTION_LINE = cell(3, 4)
      UEB_SLASH = "#{cell(4, 5, 6)}#{cell(3, 4)}".freeze
      RADICAL = cell(3, 4, 5)
      RADICAL_TERMINATION = cell(1, 2, 4, 5, 6)
      CELL_SEPARATOR = cell(2)
      PLUS = "#{cell(5)}#{cell(2, 3, 5)}".freeze
      MINUS = "#{cell(5)}#{cell(3, 6)}".freeze
      TIMES = "#{cell(5)}#{cell(2, 3, 6)}".freeze
      DOT_OPERATOR = "#{cell(5)}#{cell(2, 5, 6)}".freeze
      DIVIDED_BY = "#{cell(5)}#{cell(3, 4)}".freeze
      EQUALS = "#{cell(5)}#{cell(2, 3, 5, 6)}".freeze
      LESS_THAN = "#{cell(4)}#{cell(1, 2, 6)}".freeze
      GREATER_THAN = "#{cell(4, 5)}#{cell(3, 4, 5)}".freeze
      PLUS_MINUS = "#{PLUS}#{MINUS}".freeze
      MINUS_PLUS = "#{MINUS}#{PLUS}".freeze
      COMMA = cell(2)
      PERIOD = cell(2, 5, 6)
      EXCLAMATION = cell(2, 3, 5)
      COLON = cell(2, 5)
      SEMICOLON = cell(2, 3)

      SIGNS = {
        "+" => PLUS, "−" => MINUS, "-" => MINUS,
        "×" => TIMES, "*" => TIMES,
        "·" => DOT_OPERATOR, "⋅" => DOT_OPERATOR,
        "÷" => DIVIDED_BY, "/" => DIVIDED_BY,
        "=" => EQUALS, "<" => LESS_THAN, ">" => GREATER_THAN,
        "±" => PLUS_MINUS, "∓" => MINUS_PLUS,
        "," => COMMA, "." => PERIOD, "!" => EXCLAMATION,
        ":" => COLON, ";" => SEMICOLON
      }.freeze

      FENCE_CELLS = {
        "left parenthesis" => cell(1, 2, 3, 5, 6),
        "right parenthesis" => cell(2, 3, 4, 5, 6),
        "left square bracket" => cell(2, 4, 6),
        "right square bracket" => cell(1, 2, 4, 5, 6),
      }.freeze

      PUNCTUATION = {
        "(" => FENCE_CELLS.fetch("left parenthesis"),
        ")" => FENCE_CELLS.fetch("right parenthesis"),
        "[" => FENCE_CELLS.fetch("left square bracket"),
        "]" => FENCE_CELLS.fetch("right square bracket"),
        "," => COMMA,
        "." => PERIOD,
        ":" => COLON,
        ";" => SEMICOLON,
        "!" => EXCLAMATION,
      }.freeze

      def initialize(formula, braille: :nemeth)
        super(formula)
        @braille = braille.to_sym
      end

      private

      attr_reader :braille

      def number(value)
        text = value.to_s
        return "" if text.empty?

        if text.include?(".")
          whole, fractional = text.split(".", 2)
          "#{NUMBER_SIGN}#{digit_cells(whole)}#{DECIMAL_POINT}" \
            "#{digit_cells(fractional)}"
        else
          braille_digits(text)
        end
      end

      def digit_cells(text)
        text.each_char.filter_map { |char| DIGIT_CELLS[char] }.join
      end

      def braille_digits(text)
        cells = digit_cells(text)
        cells.empty? ? "" : "#{NUMBER_SIGN}#{cells}"
      end

      def identifier(token)
        text = token.to_s
        return "" if text.empty?
        return braille_letters(text) if text.match?(/\A[A-Za-z]+\z/)
        return SIGNS.fetch(text) if SIGNS.key?(text)

        spell(Vocabulary.token_word(text))
      end

      def braille_letters(text)
        text.each_char.filter_map do |char|
          lower = char.downcase
          cell = LETTERS[lower]
          next unless cell

          char == lower ? cell : "#{CAPITAL}#{cell}"
        end.join
      end

      # Spells English words (and the fallback linear text) in Grade 1 cells:
      # letters, digits after one number sign, spaces, and basic punctuation.
      def spell(text)
        result = +""
        in_number = false
        text.to_s.each_char do |char|
          if (cell = DIGIT_CELLS[char])
            result << NUMBER_SIGN unless in_number
            result << cell
            in_number = true
          elsif char == " "
            result << " "
            in_number = false
          elsif (cell = LETTERS[char.downcase])
            result << (char == char.downcase ? cell : "#{CAPITAL}#{cell}")
            in_number = false
          elsif (cell = PUNCTUATION[char])
            result << cell
            in_number = false
          else
            word = Vocabulary.token_word(char)
            unless word == char
              result << " " << spell(word)
            end
            in_number = false
          end
        end
        result
      end

      def fraction(numerator, denominator)
        marker = braille == :ueb ? UEB_SLASH : FRACTION_LINE
        "#{numerator} #{marker} #{denominator}"
      end

      def square_root(radicand)
        "#{RADICAL} #{radicand} #{RADICAL_TERMINATION}"
      end

      def root(radicand, index)
        return square_root(radicand) if index.to_s.empty?

        "#{index} #{RADICAL} #{radicand} #{RADICAL_TERMINATION}"
      end

      def power(base, exponent)
        return base.to_s if exponent.to_s.empty?

        "#{base} #{SUPERSCRIPT} #{exponent} #{BASELINE}"
      end

      def subscript(base, script)
        return base.to_s if script.to_s.empty?

        "#{base} #{SUBSCRIPT} #{script} #{BASELINE}"
      end

      def subsup(base, sub, sup)
        parts = [base.to_s]
        parts << "#{SUBSCRIPT} #{sub} #{BASELINE}" unless sub.to_s.empty?
        parts << "#{SUPERSCRIPT} #{sup} #{BASELINE}" unless sup.to_s.empty?
        parts.reject(&:empty?).join(" ")
      end

      def scripts(base, sub, sup)
        subsup(base, sub, sup)
      end

      def fence(open_word, body, close_word)
        [fence_cell(open_word), body, fence_cell(close_word)]
          .compact.reject(&:empty?).join(" ")
      end

      def fence_cell(word)
        return nil if word.nil? || word.empty?

        FENCE_CELLS.fetch(word) { spell(word) }
      end

      def delimiter_mark(word)
        fence_cell(word)
      end

      def matrix_body(rows, open_word, close_word)
        width = rows.map(&:length).max || 0
        parts = [spell("start matrix"),
                 number(rows.length.to_s), spell("by"), number(width.to_s)]
        rows.each_with_index do |cells, index|
          parts << spell("row")
          parts << number((index + 1).to_s)
          cells.each_with_index do |cell, cell_index|
            parts << CELL_SEPARATOR if cell_index.positive?
            parts << cell
          end
        end
        parts << spell("end matrix")
        body = parts.reject { |part| part.nil? || part.empty? }.join(" ")
        [fence_cell(open_word), body, fence_cell(close_word)]
          .compact.reject(&:empty?).join(" ")
      end

      def function(name, argument)
        [spell(name), argument].compact.reject(&:empty?).join(" ")
      end

      def binary_operation(name, left, right)
        [left, spell(name), right].compact.reject(&:empty?).join(" ")
      end

      def nary(kind, lower, upper, operand)
        parts = [spell(kind)]
        parts << "#{SUBSCRIPT} #{lower} #{BASELINE}" unless lower.to_s.empty?
        parts << "#{SUPERSCRIPT} #{upper} #{BASELINE}" unless upper.to_s.empty?
        parts << operand unless operand.to_s.empty?
        parts.reject { |part| part.nil? || part.empty? }.join(" ")
      end

      def limit(sub, sup)
        scripts(spell("limit"), sub, sup)
      end

      def overset(base, script)
        return base.to_s if script.to_s.empty?

        "#{base} #{SUPERSCRIPT} #{script} #{BASELINE}"
      end

      def underset(base, script)
        return base.to_s if script.to_s.empty?

        "#{base} #{SUBSCRIPT} #{script} #{BASELINE}"
      end

      def text(value)
        spell(value)
      end

      def linebreak
        spell("newline")
      end

      def uncertainty_rendered(phrase)
        spell(phrase)
      end

      def fallback_text(linear)
        spell(linear)
      end
    end
  end
end
