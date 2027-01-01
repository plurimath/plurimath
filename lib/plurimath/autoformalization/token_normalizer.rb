# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # Lexes canonical AsciiMath (the Plurimath AsciiMath writer's output) or
    # Lean 4 statement text into a common token vocabulary and applies the
    # deterministic token rewrites the alignment checks compare on:
    #
    # * operator, relation, connective and Greek-letter spellings normalize
    #   to one symbol per meaning (for example AsciiMath +ge+ and Lean +≥+
    #   both become +≥+; AsciiMath +alpha+ and Lean +α+ both become +α+);
    # * +frac(A)(B)+ becomes +( A ) / ( B )+;
    # * +sqrt ( x )+ (a function call on one atom) becomes +sqrt x+;
    # * redundant parentheses around a single token are removed;
    # * implicit multiplication between adjacent operands becomes +*+.
    #
    # The vocabulary is deliberately closed and syntactic: only the
    # spellings listed here are unified, everything else stays an
    # identifier token and is compared literally.
    module TokenNormalizer
      LOGICAL_OPS = %w[∀ ∃ ∧ ∨ ¬ → ↔].freeze
      RELATION_OPS = %w[= ≠ < > ≤ ≥ ∈].freeze
      CONNECTIVE_OPS = (LOGICAL_OPS + RELATION_OPS).freeze
      ARITHMETIC_OPS = %w[+ - * / ^].freeze
      FUNCTION_OPS = %w[
        sqrt sum prod int lim abs sin cos tan cot sec csc
        sinh cosh tanh log exp floor ceil mod
      ].freeze
      OPERATOR_OPS = (CONNECTIVE_OPS + ARITHMETIC_OPS + FUNCTION_OPS).freeze
      TYPE_CONSTANTS = %w[ℝ ℕ ℤ ℚ ℂ Prop Type Sort].freeze
      PUNCTUATION = ["(", ")", "[", "]", "{", "}", ",", ":", ";", "_",
                     ".", "|", "text"].freeze
      NUMBER = /\A\d+(?:\.\d+)?\z/

      CHAR_MAP = {
        "∀" => "∀", "∃" => "∃", "∧" => "∧", "∨" => "∨", "¬" => "¬",
        "→" => "→", "↔" => "↔", "⇒" => "→", "⇔" => "↔", "⟹" => "→",
        "⟺" => "↔", "−" => "-", "·" => "*", "×" => "*", "⋅" => "*",
        "≤" => "≤", "≥" => "≥", "≠" => "≠", "∈" => "∈", "=" => "=",
        "<" => "<", ">" => ">", "+" => "+", "-" => "-", "*" => "*",
        "/" => "/", "^" => "^", "(" => "(", ")" => ")", "[" => "[",
        "]" => "]", "{" => "{", "}" => "}", "," => ",", ":" => ":",
        ";" => ";", "_" => "_", "." => ".", "|" => "|",
        "ℝ" => "ℝ", "ℕ" => "ℕ", "ℤ" => "ℤ", "ℚ" => "ℚ", "ℂ" => "ℂ"
      }.freeze

      BLACKBOARD = {
        "R" => "ℝ", "N" => "ℕ", "Z" => "ℤ", "Q" => "ℚ", "C" => "ℂ"
      }.freeze
      # The AsciiMath writer emits MathML double-struck content as the
      # placeholder mathbb("P{RR}") etc.; accept those spellings too.
      BLACKBOARD_PLACEHOLDERS = {
        "R" => "ℝ", "N" => "ℕ", "Z" => "ℤ", "Q" => "ℚ", "C" => "ℂ",
        "RR" => "ℝ", "NN" => "ℕ", "ZZ" => "ℤ", "QQ" => "ℚ", "CC" => "ℂ"
      }.freeze

      COMMON_ALIASES = {
        "alpha" => "α", "beta" => "β", "gamma" => "γ", "delta" => "δ",
        "epsilon" => "ε", "varepsilon" => "ε", "zeta" => "ζ", "eta" => "η",
        "theta" => "θ", "vartheta" => "θ", "iota" => "ι", "kappa" => "κ",
        "lambda" => "λ", "mu" => "μ", "nu" => "ν", "xi" => "ξ",
        "omicron" => "ο", "pi" => "π", "rho" => "ρ", "sigma" => "σ",
        "tau" => "τ", "upsilon" => "υ", "phi" => "φ", "varphi" => "φ",
        "chi" => "χ", "psi" => "ψ", "omega" => "ω",
        "Gamma" => "Γ", "Delta" => "Δ", "Theta" => "Θ", "Lambda" => "Λ",
        "Xi" => "Ξ", "Pi" => "Π", "Sigma" => "Σ", "Phi" => "Φ",
        "Psi" => "Ψ", "Omega" => "Ω", "infty" => "∞", "oo" => "∞"
      }.freeze

      ASCIIMATH_ALIASES = {
        "forall" => "∀", "exists" => "∃", "in" => "∈",
        "ge" => "≥", "geq" => "≥", "le" => "≤", "leq" => "≤",
        "gt" => ">", "lt" => "<", "ne" => "≠", "neq" => "≠",
        "Rightarrow" => "→", "implies" => "→",
        "hArr" => "↔", "Leftrightarrow" => "↔", "iff" => "↔",
        "wedge" => "∧", "land" => "∧", "vee" => "∨", "lor" => "∨",
        "not" => "¬", "neg" => "¬", "lnot" => "¬",
        "cdot" => "*", "times" => "*", "div" => "/",
        "ln" => "log", "dfrac" => "frac",
        "RR" => "ℝ", "NN" => "ℕ", "ZZ" => "ℤ", "QQ" => "ℚ",
        "CC" => "ℂ"
      }.merge(COMMON_ALIASES).freeze

      LEAN_ALIASES = {
        "Real.sqrt" => "sqrt", "Real.sin" => "sin", "Real.cos" => "cos",
        "Real.tan" => "tan", "Real.exp" => "exp", "Real.log" => "log",
        "Real.abs" => "abs", "Real.pi" => "π", "Real.cot" => "cot",
        "Nat" => "ℕ", "Int" => "ℤ", "Rat" => "ℚ", "Real" => "ℝ",
        "Complex" => "ℂ"
      }.merge(COMMON_ALIASES).freeze

      QUOTED_ALIASES = {
        "P{lor}" => "∨", "P{land}" => "∧"
      }.freeze

      WORD_ALIASES = {
        asciimath: ASCIIMATH_ALIASES,
        lean: LEAN_ALIASES,
      }.freeze

      MULTI_CHAR_OPS = {
        ">=" => "≥", "<=" => "≤", "!=" => "≠", "->" => "→"
      }.freeze
      IDENTIFIER = /[\p{L}_][\p{L}\p{N}_'!?]*/
      NUMBER_LITERAL = /\d+(?:\.\d+)?/

      module_function

      # Lex +text+ in +style+ (:asciimath or :lean) and return the
      # normalized token array.
      def normalize(text, style: :asciimath)
        tokens = lex(preprocess(text.to_s), style: style)
        normalize_tokens(tokens)
      end

      # Normalize an already lexed token array.
      def normalize_tokens(tokens)
        tokens = rewrite_frac(tokens)
        tokens = rewrite_function_calls(tokens)
        tokens = strip_single_token_parens(tokens)
        tokens = insert_implicit_multiplications(tokens)
        strip_single_token_parens(tokens)
      end

      def preprocess(text)
        normalized = text.unicode_normalize(:nfc)
        normalized = normalized.gsub(/mathbb\(\s*"P\{([A-Za-z]+)\}"\s*\)/) do
          BLACKBOARD_PLACEHOLDERS.fetch(Regexp.last_match(1),
                                        Regexp.last_match(0))
        end
        normalized.gsub(/mathbb\(\s*([A-Za-z]+)\s*\)/) do
          BLACKBOARD.fetch(Regexp.last_match(1), Regexp.last_match(0))
        end
      end

      def lex(text, style:)
        tokens = []
        index = 0
        length = text.length
        while index < length
          char = text[index]
          if char.match?(/\s/)
            index += 1
          elsif char == '"'
            token, index = lex_quoted(text, index)
            tokens << token if token
          elsif char == "^" && text[index + 1] == "^"
            tokens << "∧"
            index += 2
          elsif (multi = text[index, 2]) && MULTI_CHAR_OPS.key?(multi)
            tokens << MULTI_CHAR_OPS.fetch(multi)
            index += 2
          elsif CHAR_MAP.key?(char)
            tokens << CHAR_MAP.fetch(char)
            index += 1
          elsif char.match?(/\d/)
            number = NUMBER_LITERAL.match(text, index)[0]
            tokens << number
            index += number.length
          elsif identifier_char?(char)
            token, index = lex_identifier(text, index, style: style, tokens: tokens)
            tokens << token if token
          else
            tokens << char
            index += 1
          end
        end
        tokens
      end

      def lex_quoted(text, index)
        closing = text.index('"', index + 1)
        return ["text", index + 1] unless closing

        content = text[(index + 1)...closing]
        token = if QUOTED_ALIASES.key?(content)
                  QUOTED_ALIASES.fetch(content)
                elsif content.start_with?("P{")
                  nil
                else
                  "text"
                end
        [token, closing + 1]
      end

      def identifier_char?(char)
        char.match?(/[\p{L}_]/)
      end

      def lex_identifier(text, index, style:, tokens:)
        raw = IDENTIFIER.match(text, index)[0]
        cursor = index + raw.length
        raw, cursor = read_dotted(text, raw, cursor)
        if raw == "rm" && text[cursor] == "("
          return lex_roman(text, cursor, style: style, tokens: tokens)
        end

        [alias_token(raw, style), cursor]
      end

      def read_dotted(text, raw, cursor)
        loop do
          break unless text[cursor] == "."
          break unless text[cursor + 1]&.match?(/[\p{L}_]/)

          next_part = IDENTIFIER.match(text, cursor + 1)&.[](0)
          break if next_part.nil?

          raw += ".#{next_part}"
          cursor += 1 + next_part.length
        end
        [raw, cursor]
      end

      # AsciiMath writes \mathrm{x} as rm(x); its content is ordinary roman
      # identifier text, so lex it as text after consuming the wrapper.
      def lex_roman(text, index, style:, tokens:)
        closing = text.index(")", index + 1)
        return ["rm", index + 1] unless closing

        inner = text[(index + 1)...closing]
        tokens.concat(normalize_tokens(lex(preprocess(inner), style: style)))
        [nil, closing + 1]
      end

      def alias_token(raw, style)
        aliases = WORD_ALIASES.fetch(style, ASCIIMATH_ALIASES)
        aliases.fetch(raw, raw)
      end

      # frac ( A ) ( B )  =>  ( A ) / ( B ), recursively.
      def rewrite_frac(tokens)
        result = []
        index = 0
        while index < tokens.length
          if tokens[index] == "frac"
            first, after_first = read_group(tokens, index + 1)
            second, after_second = read_group(tokens, after_first)
            if first && second
              result << "("
              result.concat(rewrite_frac(first))
              result << ")" << "/" << "("
              result.concat(rewrite_frac(second))
              result << ")"
              index = after_second
              next
            end
          end
          result << tokens[index]
          index += 1
        end
        result
      end

      # Reads a parenthesized group starting at +index+; returns [inner,
      # index_after_close] or [nil, index].
      def read_group(tokens, index)
        return [nil, index] unless tokens[index] == "("

        depth = 0
        inner = []
        cursor = index
        while cursor < tokens.length
          token = tokens[cursor]
          if token == "("
            depth += 1
            inner << token if depth > 1
          elsif token == ")"
            depth -= 1
            return [inner, cursor + 1] if depth.zero?

            inner << token
          else
            inner << token
          end
          cursor += 1
        end
        [nil, index]
      end

      # sqrt ( x ) => sqrt x for a single-token argument.
      def rewrite_function_calls(tokens)
        result = []
        index = 0
        while index < tokens.length
          token = tokens[index]
          if FUNCTION_OPS.include?(token) && tokens[index + 1] == "(" &&
              tokens[index + 2] && tokens[index + 3] == ")" &&
              single_argument?(tokens[index + 2])
            result << token << tokens[index + 2]
            index += 4
            next
          end
          result << token
          index += 1
        end
        result
      end

      def single_argument?(token)
        identifier_token?(token) || NUMBER.match?(token) ||
          TYPE_CONSTANTS.include?(token)
      end

      def identifier_token?(token)
        token.match?(/\A[\p{L}_][\p{L}\p{N}_'!?.]*\z/) &&
          !OPERATOR_OPS.include?(token) && !TYPE_CONSTANTS.include?(token) &&
          !PUNCTUATION.include?(token) && token != "frac"
      end

      # Removes parentheses wrapping exactly one token, repeatedly.
      def strip_single_token_parens(tokens)
        result = tokens.dup
        loop do
          reduced = false
          output = []
          index = 0
          while index < result.length
            if result[index] == "(" && result[index + 2] == ")" &&
                single_argument?(result[index + 1]) &&
                !(index.positive? && FUNCTION_OPS.include?(result[index - 1]))
              output << result[index + 1]
              index += 3
              reduced = true
            else
              output << result[index]
              index += 1
            end
          end
          result = output
          break unless reduced
        end
        result
      end

      def insert_implicit_multiplications(tokens)
        output = []
        tokens.each do |token|
          if !output.empty? && operand_end?(output.last) &&
              operand_start?(token)
            output << "*"
          end
          output << token
        end
        output
      end

      def operand_end?(token)
        identifier_token?(token) || NUMBER.match?(token) || token == ")" ||
          token == "|"
      end

      def operand_start?(token)
        identifier_token?(token) || NUMBER.match?(token) || token == "(" ||
          FUNCTION_OPS.include?(token) || TYPE_CONSTANTS.include?(token)
      end
    end
  end
end
