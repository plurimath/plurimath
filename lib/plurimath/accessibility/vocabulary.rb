# frozen_string_literal: true

module Plurimath
  module Accessibility
    # Shared word tables for the local speech and braille generators. The
    # token is the Unicode text a symbol node denotes; both generators use
    # the same spoken name for it, the braille renderer either maps it to a
    # braille sign or spells the spoken name in Grade 1 cells.
    module Vocabulary
      TOKEN_WORDS = {
        "+" => "plus", "−" => "minus", "-" => "minus",
        "×" => "times", "*" => "times",
        "·" => "dot", "⋅" => "dot",
        "÷" => "divided by", "/" => "divided by",
        "=" => "equals", "≠" => "not equal to",
        "≈" => "approximately equal to", "≡" => "identical to",
        "≢" => "not identical to", "≅" => "congruent to",
        "∼" => "similar to", "∝" => "proportional to",
        "<" => "less than", ">" => "greater than",
        "≤" => "less than or equal to", "≥" => "greater than or equal to",
        "≪" => "much less than", "≫" => "much greater than",
        "±" => "plus or minus", "∓" => "minus or plus",
        "→" => "arrow", "←" => "left arrow", "↔" => "left right arrow",
        "⇒" => "implies", "⇐" => "implied by", "⇔" => "if and only if",
        "↦" => "maps to",
        "∈" => "element of", "∉" => "not an element of",
        "⊂" => "subset of", "⊃" => "superset of",
        "⊆" => "subset of or equal to", "⊇" => "superset of or equal to",
        "∪" => "union", "∩" => "intersection",
        "∧" => "and", "∨" => "or", "¬" => "not",
        "∀" => "for all", "∃" => "there exists",
        "∄" => "there does not exist", "∅" => "empty set",
        "∞" => "infinity", "∂" => "partial", "∇" => "nabla",
        "∑" => "sum", "∏" => "product", "∫" => "integral",
        "∮" => "contour integral",
        "!" => "factorial", "," => "comma", ";" => "semicolon",
        ":" => "colon", "." => "point", "'" => "prime", "′" => "prime",
        "″" => "double prime", "°" => "degrees", "%" => "percent",
        "∠" => "angle", "⊥" => "perpendicular to",
        "∥" => "parallel to", "|" => "vertical bar", "‖" => "double vertical bar",
        "…" => "ellipsis", "⋯" => "ellipsis", "⋮" => "vertical ellipsis",
        "⋱" => "diagonal ellipsis"
      }.freeze

      GREEK_LETTERS = {
        "α" => "alpha", "β" => "beta", "γ" => "gamma", "δ" => "delta",
        "ε" => "epsilon", "ϵ" => "epsilon", "ζ" => "zeta", "η" => "eta",
        "θ" => "theta", "ϑ" => "theta", "ι" => "iota", "κ" => "kappa",
        "ϰ" => "kappa", "λ" => "lambda", "μ" => "mu", "µ" => "mu",
        "ν" => "nu", "ξ" => "xi", "ο" => "omicron", "π" => "pi",
        "ϖ" => "pi", "ρ" => "rho", "ϱ" => "rho", "σ" => "sigma",
        "ς" => "final sigma", "τ" => "tau", "υ" => "upsilon", "φ" => "phi",
        "ϕ" => "phi", "χ" => "chi", "ψ" => "psi", "ω" => "omega",
        "Α" => "capital alpha", "Β" => "capital beta", "Γ" => "capital gamma",
        "Δ" => "capital delta", "Ε" => "capital epsilon", "Ζ" => "capital zeta",
        "Η" => "capital eta", "Θ" => "capital theta", "Ι" => "capital iota",
        "Κ" => "capital kappa", "Λ" => "capital lambda", "Μ" => "capital mu",
        "Ν" => "capital nu", "Ξ" => "capital xi", "Ο" => "capital omicron",
        "Π" => "capital pi", "Ρ" => "capital rho", "Σ" => "capital sigma",
        "Τ" => "capital tau", "Υ" => "capital upsilon", "Φ" => "capital phi",
        "Χ" => "capital chi", "Ψ" => "capital psi", "Ω" => "capital omega"
      }.freeze

      FUNCTION_WORDS = {
        "sin" => "sine", "cos" => "cosine", "tan" => "tangent",
        "cot" => "cotangent", "sec" => "secant", "csc" => "cosecant",
        "arcsin" => "arcsine", "arccos" => "arccosine",
        "arctan" => "arctangent", "arccot" => "arccotangent",
        "arcsec" => "arcsecant", "arccsc" => "arccosecant",
        "sinh" => "hyperbolic sine", "cosh" => "hyperbolic cosine",
        "tanh" => "hyperbolic tangent", "coth" => "hyperbolic cotangent",
        "sech" => "hyperbolic secant", "csch" => "hyperbolic cosecant",
        "arsinh" => "inverse hyperbolic sine",
        "arcosh" => "inverse hyperbolic cosine",
        "artanh" => "inverse hyperbolic tangent",
        "ln" => "natural logarithm", "log" => "logarithm",
        "lg" => "logarithm base 10", "lb" => "binary logarithm",
        "exp" => "exponential", "gcd" => "greatest common divisor",
        "lcm" => "least common multiple", "max" => "maximum",
        "min" => "minimum", "det" => "determinant", "dim" => "dimension",
        "ker" => "kernel", "arg" => "argument", "deg" => "degree",
        "hom" => "homomorphism", "glb" => "greatest lower bound",
        "lub" => "least upper bound", "inf" => "infimum",
        "sup" => "supremum", "lim" => "limit",
        "liminf" => "limit inferior", "limsup" => "limit superior",
        "mod" => "modulo", "abs" => "absolute value", "norm" => "norm",
        "floor" => "floor", "ceil" => "ceiling", "bar" => "bar",
        "hat" => "hat", "vec" => "vector", "dot" => "dot",
        "ddot" => "double dot", "tilde" => "tilde",
        "obrace" => "overbrace", "ubrace" => "underbrace",
        "ul" => "underline", "longdiv" => "long division"
      }.freeze

      FENCE_WORDS = {
        "(" => "left parenthesis", ")" => "right parenthesis",
        "[" => "left square bracket", "]" => "right square bracket",
        "{" => "left brace", "}" => "right brace",
        "|" => "vertical bar", "‖" => "double vertical bar",
        "⟨" => "left angle bracket", "⟩" => "right angle bracket",
        "〈" => "left angle bracket", "〉" => "right angle bracket",
        "⌊" => "left floor", "⌋" => "right floor",
        "⌈" => "left ceiling", "⌉" => "right ceiling",
        "〖" => "left white square bracket",
        "〗" => "right white square bracket"
      }.freeze

      NARY_WORDS = {
        "∑" => "sum", "∏" => "product", "∐" => "coproduct",
        "∫" => "integral", "∬" => "double integral",
        "∭" => "triple integral", "⨌" => "quadruple integral",
        "∮" => "contour integral", "∯" => "surface integral",
        "∰" => "volume integral", "∱" => "clockwise contour integral",
        "∲" => "clockwise contour integral",
        "∳" => "anticlockwise contour integral",
        "⋃" => "union", "⋂" => "intersection", "⨁" => "direct sum",
        "⨂" => "tensor product"
      }.freeze

      module_function

      def token_word(token)
        token = Utility.html_entity_to_unicode(token.to_s)
        return TOKEN_WORDS[token] if TOKEN_WORDS.key?(token)
        return GREEK_LETTERS[token] if GREEK_LETTERS.key?(token)

        if token.match?(/\A[A-Za-z]+\z/)
          word = FUNCTION_WORDS[token.downcase]
          return word if word
        end
        token
      end

      def function_word(name)
        key = name.to_s
        FUNCTION_WORDS.fetch(key, key)
      end

      def fence_word(token)
        FENCE_WORDS.fetch(token.to_s, token.to_s)
      end

      def delimiter_word(token, side)
        token = token.to_s
        word = FENCE_WORDS[token]
        if word
          return "#{side} #{word}" if %w[vertical bar double vertical bar].include?(word)

          return word
        end
        "#{side} #{token}"
      end

      def nary_word(token)
        token = Utility.html_entity_to_unicode(token.to_s)
        NARY_WORDS.fetch(token) { token_word(token) }
      end

      # The English sentence shared by the local speech generator and the
      # local braille generator (which spells it in Grade 1 cells).
      def uncertainty_phrase(parts)
        value = parts[:value]
        magnitude = parts[:magnitude]
        factor = parts[:factor]
        probability = parts[:probability]
        lower = parts[:lower]
        upper = parts[:upper]
        unit = parts[:unit]
        parts = []
        if magnitude
          parts << [value, "plus or minus", magnitude].compact.join(" ")
        elsif lower || upper
          interval = [lower, upper].compact.join(" to ")
          parts << [value, "with coverage interval from", interval].compact.join(" ")
        else
          parts << value
        end
        parts << "coverage factor #{factor}" if factor
        parts << "coverage probability #{probability}" if probability
        parts << unit if unit
        parts.reject { |part| part.nil? || part.empty? }.join(", ")
      end
    end
  end
end
