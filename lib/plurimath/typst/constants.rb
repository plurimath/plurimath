# frozen_string_literal: true

module Plurimath
  class Typst
    # Typst math syntax tables: shorthands, function names, predefined
    # operators, accents, spaces, delimiter pairs and the characters that
    # need an escape when the writer emits them.
    module Constants
      # Typst's math shorthand sequences (typst-syntax ast.rs,
      # MathShorthand::LIST), as shorthand text => Unicode character.
      SHORTHANDS = Plurimath.shareable({
        "..." => "…",
        "-" => "−",
        "*" => "∗",
        "~" => "∼",
        "!=" => "≠",
        ":=" => "≔",
        "::=" => "⩴",
        "=:" => "≕",
        "<<" => "≪",
        "<<<" => "⋘",
        ">>" => "≫",
        ">>>" => "⋙",
        "<=" => "≤",
        ">=" => "≥",
        "->" => "→",
        "-->" => "⟶",
        "|->" => "↦",
        ">->" => "↣",
        "->>" => "↠",
        "<-" => "←",
        "<--" => "⟵",
        "<-<" => "↢",
        "<<-" => "↞",
        "<->" => "↔",
        "<-->" => "⟷",
        "~>" => "⇝",
        "~~>" => "⟿",
        "<~" => "⇜",
        "<~~" => "⬳",
        "=>" => "⇒",
        "|=>" => "⤇",
        "==>" => "⟹",
        "<==" => "⟸",
        "<=>" => "⇔",
        "<==>" => "⟺",
        "[|" => "⟦",
        "|]" => "⟧",
        "||" => "‖",
      }.freeze)
      SHORTHAND_KEYS = Plurimath.shareable(
        SHORTHANDS.keys.sort_by { |key| -key.length },
      )

      # Typst's predefined text operators (math/op.rs). The value is the
      # Formula function class name, or nil when the Formula model has no
      # class for the operator (it reads as a symbol then). +limits+ lists
      # the operators Typst gives display limits by default.
      OPERATORS = Plurimath.shareable({
        "arccos" => "Arccos",
        "arcsin" => "Arcsin",
        "arctan" => "Arctan",
        "arg" => nil,
        "cos" => "Cos",
        "cosh" => "Cosh",
        "cot" => "Cot",
        "coth" => "Coth",
        "csc" => "Csc",
        "csch" => "Csch",
        "ctg" => nil,
        "deg" => "Deg",
        "det" => "Det",
        "dim" => "Dim",
        "exp" => "Exp",
        "gcd" => "Gcd",
        "lcm" => "Lcm",
        "hom" => "Hom",
        "id" => nil,
        "im" => nil,
        "inf" => "Inf",
        "ker" => "Ker",
        "lg" => "Lg",
        "lim" => "Lim",
        "liminf" => "Liminf",
        "limsup" => "Limsup",
        "ln" => "Ln",
        "log" => "Log",
        "max" => "Max",
        "min" => "Min",
        "mod" => nil,
        "Pr" => nil,
        "sec" => "Sec",
        "sech" => "Sech",
        "sin" => "Sin",
        "sinc" => nil,
        "sinh" => "Sinh",
        "sup" => "Sup",
        "tan" => "Tan",
        "tanh" => "Tanh",
        "tg" => nil,
        "tr" => nil,
      }.freeze)
      OPERATOR_NAMES = Plurimath.shareable(OPERATORS.keys.to_h { |k| [k, true] }.freeze)

      # Typst math functions this reader maps to Formula nodes.
      FUNCTIONS = Plurimath.shareable(%w[
        abs accent attach bb binom bold cal cancel cases ceil class
        display floor frac frak inline italic lr mat mid mono
        norm op overbrace overbracket overline overparen overshell
        primes root round sans scr script scripts serif sscript sqrt
        stretch underline underbrace underbracket underparen undershell
        upright vec
      ].to_h { |name| [name, true] }.freeze)

      # Accents callable in math mode (math/accent.rs and the Accent
      # reference): name => [symbol kind, accent character].
      ACCENTS = Plurimath.shareable({
        "grave" => "Grave",
        "acute" => "Acute",
        "acute.double" => "AcuteDouble",
        "hat" => "Hat",
        "tilde" => "Tilde",
        "macron" => "Bar",
        "dash" => "Bar",
        "breve" => "Breve",
        "dot" => "Dot",
        "dot.double" => "Ddot",
        "diaer" => "Ddot",
        "dot.triple" => "DotTriple",
        "dot.quad" => "DotQuad",
        "circle" => "Circle",
        "caron" => "Caron",
        "arrow" => "Vec",
        "arrow.l" => "ArrowL",
        "arrow.l.r" => "Overleftrightarrow",
        "harpoon" => "Harpoon",
        "harpoon.lt" => "HarpoonLt",
      }.freeze)

      # The generic accent characters accepted by accent(base, accent).
      ACCENT_MARKS = Plurimath.shareable({
        "`" => "Grave",
        "´" => "Acute",
        "^" => "Hat",
        "~" => "Tilde",
        "¯" => "Bar",
        "‾" => "Bar",
        "˘" => "Breve",
        "." => "Dot",
        "¨" => "Ddot",
        "∘" => "Circle",
        "˝" => "AcuteDouble",
        "ˇ" => "Caron",
        "→" => "Vec",
        "←" => "ArrowL",
        "↔" => "Overleftrightarrow",
        "⇀" => "Harpoon",
        "↼" => "HarpoonLt",
      }.freeze)

      # Math spacing functions (math/mod.rs).
      SPACES = Plurimath.shareable({
        "thin" => "&#x2009;",
        "med" => "&#x205f;",
        "thick" => "&#x2004;",
        "quad" => "&#x2003;",
        "wide" => "&#x2003;&#x2003;",
      }.freeze)

      # Delimiter pairings from Typst's math/lr.rs: the right delimiter
      # inferred for a left delimiter given to mat/vec/cases as +delim: "..."+.
      DELIMITER_PAIRS = Plurimath.shareable({
        "(" => ")",
        "⟮" => "⟯",
        "⦇" => "⦈",
        "⦅" => "⦆",
        "⦓" => "⦔",
        "⦕" => "⦖",
        "{" => "}",
        "⦃" => "⦄",
        "[" => "]",
        "⦍" => "⦐",
        "⦏" => "⦎",
        "⟦" => "⟧",
        "⦋" => "⦌",
        "❲" => "❳",
        "⟬" => "⟭",
        "⦗" => "⦘",
        "⟅" => "⟆",
        "⎰" => "⎱",
        "⎱" => "⎰",
        "⧘" => "⧙",
        "⧚" => "⧛",
        "⟨" => "⟩",
        "⧼" => "⧽",
        "⦑" => "⦒",
        "⦉" => "⦊",
        "⟪" => "⟫",
        "⌜" => "⌝",
        "⌞" => "⌟",
        "|" => "|",
        "‖" => "‖",
        "⦀" => "⦀",
        "⦙" => "⦙",
        "⦚" => "⦚",
        "⌊" => "⌋",
        "⌈" => "⌉",
      }.freeze)

      # Characters Typst lexes as math opening/closing delimiters
      # (Unicode MathClass Opening/Closing among the symbols Typst defines).
      OPEN_DELIMITERS = Plurimath.shareable(
        "( [ { ⟨ 〈 ⟦ ⟪ ⌊ ⌈ ⌜ ⌞ ❲ ⟬ ⟮ ⦇ ⦅ ⦃ ⦋ ⦍ ⦏ ⦑ ⦓ ⦕ ⦗ ⟅ ⎰ ⧘ ⧚ ⧼ ⦉ ⧝ ⧟"
          .split.to_h { |char| [char, true] }.freeze,
      )
      CLOSE_DELIMITERS = Plurimath.shareable(
        ") ] } ⟩ 〉 ⟧ ⟫ ⌋ ⌉ ⌝ ⌟ ❳ ⟭ ⟯ ⦈ ⦆ ⦄ ⦌ ⦐ ⦎ ⦒ ⦔ ⦖ ⦘ ⟆ ⎱ ⧙ ⧛ ⧽ ⦊"
          .split.to_h { |char| [char, true] }.freeze,
      )

      # Paren class names in Plurimath::Math::Symbols::Paren for the
      # delimiters both notations share.
      PAREN_OPEN = Plurimath.shareable({
        "(" => "Lround",
        "[" => "Lsquare",
        "{" => "Lcurly",
        "⟨" => "Langle",
        "〈" => "Langle",
        "⟦" => "Lbbrack",
        "⌊" => "Lfloor",
        "⌈" => "Lceil",
      }.freeze)
      PAREN_CLOSE = Plurimath.shareable({
        ")" => "Rround",
        "]" => "Rsquare",
        "}" => "Rcurly",
        "⟩" => "Rangle",
        "〉" => "Rangle",
        "⟧" => "Rbbrack",
        "⌋" => "Rfloor",
        "⌉" => "Rceil",
      }.freeze)

      # Characters the writer emits with an escape instead of a literal or
      # a symbol name, because Typst gives them a syntactic meaning.
      WRITER_ESCAPES = Plurimath.shareable({
        "\\" => "\\\\",
        "\"" => "\\\"",
        "'" => "\\'",
        "`" => "\\`",
        "&" => "\\&",
        "#" => "\\#",
        "$" => "\\$",
        "_" => "\\_",
        "^" => "\\^",
        "," => "\\,",
        ";" => "\\;",
        "~" => "\\~",
      }.freeze)

      # Operators and symbols the writer emits as plain ASCII/spacing.
      WRITER_LITERALS = Plurimath.shareable({
        "+" => "+",
        "−" => "-",
        "=" => "=",
        "<" => "<",
        ">" => ">",
        "!" => "!",
        ":" => ":",
        "." => ".",
        "|" => "|",
        "(" => "(",
        ")" => ")",
        "[" => "[",
        "]" => "]",
        "{" => "{",
        "}" => "}",
        " " => "",
      }.freeze)
    end
  end
end
