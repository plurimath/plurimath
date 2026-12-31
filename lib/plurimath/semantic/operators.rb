# frozen_string_literal: true

module Plurimath
  module Semantic
    # Canonical operator identities for the semantic equivalence engine.
    #
    # An operator is identified by the Unicode glyph the model symbol renders
    # in UnicodeMath (`Symbols::Plus` and a generic `Symbol` holding "+" are
    # the same operator). Several notation spellings share one identity where
    # they name the same operation (`/` and `÷` are division; `−` and `-`
    # are subtraction), while symbols that can mean different things stay
    # apart (`⋅` is `cdot`, `×` is `times`; see Profile defaults).
    module Operators
      # canonical operator name => glyphs that name it
      GLYPHS = {
        "plus" => ["+"],
        "minus" => ["\u2212", "-"],
        "cdot" => ["\u22C5", "*"],
        "times" => ["\u00D7"],
        "divide" => ["/", "\u00F7", "\u2215"],
        "power" => ["^"],
        "union" => ["\u222A"],
        "intersect" => ["\u2229"],
        "and" => ["\u2227"],
        "or" => ["\u2228"],
        "xor" => ["\u2295", "\u22BB"],
        "not" => ["\u00AC"],
        "implies" => ["\u21D2"],
        "iff" => ["\u21D4"],
        "eq" => ["="],
        "neq" => ["\u2260"],
        "lt" => ["<"],
        "gt" => [">"],
        "leq" => ["\u2264"],
        "geq" => ["\u2265"],
        "approx" => ["\u2248"],
        "equiv" => ["\u2261"],
        "cong" => ["\u2245"],
        "sim" => ["\u223C"],
        "propto" => ["\u221D"],
        "to" => ["\u2192"],
        "leftarrow" => ["\u2190"],
        "mapsto" => ["\u21A6"],
        "in" => ["\u2208"],
        "notin" => ["\u2209"],
        "ni" => ["\u220B"],
        "subset" => ["\u2282", "\u22D0"],
        "supset" => ["\u2283", "\u22D1"],
        "subseteq" => ["\u2286", "\u2288"],
        "supseteq" => ["\u2287", "\u2289"],
        "parallel" => ["\u2225"],
        "perp" => ["\u22A5"],
        "vdash" => ["\u22A2"],
        "models" => ["\u22A8"],
      }.freeze

      # Glyph => canonical operator name. Some glyphs occur in more than one
      # list above; the first definition wins and the lists are disjoint.
      GLYPH_TO_NAME = GLYPHS.each_with_object({}) do |(name, glyphs), map|
        glyphs.each { |glyph| map[glyph] ||= name }
      end.freeze

      # Operators the precedence ladder folds as arithmetic/set operations.
      INFIX = %w[plus minus cdot times divide power union intersect].freeze
      # Comparison and membership operators, folded in a left chain.
      RELATION = %w[
        eq neq lt gt leq geq approx equiv cong sim propto to leftarrow
        mapsto in notin ni subset supset subseteq supseteq parallel perp
        vdash models
      ].freeze
      # Logical connectives (`not` is parsed as a prefix operator).
      LOGIC = %w[and or xor not implies iff].freeze
      CONNECTIVE = %w[and or xor implies iff].freeze

      # Binary operator names a profile may declare associative and/or
      # commutative. `power` and `divide` are included because a caller may
      # explicitly declare them; the named profiles do not.
      AC_CAPABLE = (INFIX + %w[and or xor]).freeze

      # The declared associative/commutative set of the `:ac` profile.
      # `times` (×) is deliberately absent: it can denote a non-commutative
      # cross product. Add it explicitly with a Profile when × means
      # ordinary multiplication in your notation.
      DEFAULT_AC = %w[plus cdot union intersect and or].freeze

      # N-ary operator glyphs that name a binder head.
      NARY_BINDERS = {
        "\u2211" => "sum",
        "\u220F" => "prod",
        "\u222B" => "int",
        "\u222C" => "iint",
        "\u222D" => "iiint",
        "\u222E" => "oint",
        "\u222F" => "oiint",
        "\u2230" => "oiiint",
        "\u2210" => "coprod",
        "\u22C0" => "bigwedge",
        "\u22C1" => "bigvee",
        "\u22C2" => "bigintersect",
        "\u22C3" => "bigunion",
      }.freeze

      # Visible operator names accepted in profile configuration.
      ALIASES = {
        "+" => "plus", "plus" => "plus", "add" => "plus",
        "-" => "minus", "\u2212" => "minus", "minus" => "minus",
        "subtract" => "minus",
        "*" => "cdot", "\u22C5" => "cdot", "cdot" => "cdot",
        "dot" => "cdot", "multiply" => "cdot",
        "\u00D7" => "times", "times" => "times", "cross" => "times",
        "/" => "divide", "\u00F7" => "divide", "divide" => "divide",
        "division" => "divide",
        "^" => "power", "power" => "power",
        "\u222A" => "union", "union" => "union", "cup" => "union",
        "uu" => "union",
        "\u2229" => "intersect", "intersect" => "intersect",
        "intersection" => "intersect", "cap" => "intersect",
        "\u2227" => "and", "and" => "and", "wedge" => "and",
        "land" => "and",
        "\u2228" => "or", "or" => "or", "vee" => "or", "lor" => "or",
        "\u2295" => "xor", "\u22BB" => "xor", "xor" => "xor",
        "veebar" => "xor"
      }.freeze

      module_function

      # Canonical name of the operator whose glyph is +glyph+, or nil when
      # the symbol is not an operator.
      def operator_name(glyph)
        GLYPH_TO_NAME[glyph.to_s]
      end

      def relation?(name)
        RELATION.include?(name)
      end

      def logic?(name)
        LOGIC.include?(name)
      end

      def connective?(name)
        CONNECTIVE.include?(name)
      end

      def infix?(name)
        INFIX.include?(name)
      end

      def ac_capable?(name)
        AC_CAPABLE.include?(name)
      end

      def binder_head(glyph)
        NARY_BINDERS[glyph.to_s]
      end

      # Resolves a user-supplied operator name or glyph alias to its
      # canonical name. Raises ArgumentError for unknown or non-binary
      # operators.
      def normalize_config_name(value)
        name = ALIASES[value.to_s] ||
          ALIASES[value.to_s.downcase]
        unless name && ac_capable?(name)
          raise ArgumentError,
                "unknown associative/commutative operator " \
                "#{value.inspect}; known operators: " \
                "#{AC_CAPABLE.join(', ')}"
        end
        name
      end

      def normalize_config_names(values)
        Array(values).map { |value| normalize_config_name(value) }
      end
    end
  end
end
