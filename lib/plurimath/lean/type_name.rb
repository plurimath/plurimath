# frozen_string_literal: true

module Plurimath
  class Lean
    # A Lean type or universe name (Nat, Int, Rat, Real, Complex, Prop, Type,
    # Sort). Presentation writers use the standard mathematical spelling for
    # the numeric sorts (blackboard bold) and an upright identifier for the
    # universes; OpenMath writes the numeric sorts as setname1 symbols.
    class TypeName < Math::Core
      node_fields symbols: %i[name]

      NAMES = Plurimath.shareable(%i[nat int rat real complex prop type sort].freeze)
      ALIASES = Plurimath.shareable({
        "Nat" => :nat, "ℕ" => :nat, "NN" => :nat,
        "Int" => :int, "ℤ" => :int, "ZZ" => :int,
        "Rat" => :rat, "ℚ" => :rat, "QQ" => :rat,
        "Real" => :real, "ℝ" => :real, "RR" => :real,
        "Complex" => :complex, "ℂ" => :complex, "CC" => :complex,
        "Prop" => :prop, "Type" => :type, "Sort" => :sort
      }.freeze)

      LEAN = Plurimath.shareable({
        nat: "Nat", int: "Int", rat: "Rat", real: "Real",
        complex: "Complex", prop: "Prop", type: "Type", sort: "Sort"
      }.freeze)
      LATEX = Plurimath.shareable({
        nat: "\\mathbb{N}", int: "\\mathbb{Z}", rat: "\\mathbb{Q}",
        real: "\\mathbb{R}", complex: "\\mathbb{C}",
        prop: "\\mathrm{Prop}", type: "\\mathrm{Type}", sort: "\\mathrm{Sort}"
      }.freeze)
      ENTITY = Plurimath.shareable({
        nat: "&#x2115;", int: "&#x2124;", rat: "&#x211a;",
        real: "&#x211d;", complex: "&#x2102;"
      }.freeze)
      ASCIIMATH = Plurimath.shareable({
        nat: "NN", int: "ZZ", rat: "QQ", real: "RR", complex: "CC",
        prop: "Prop", type: "Type", sort: "Sort"
      }.freeze)

      def initialize(name = nil)
        super()
        @name = ALIASES.fetch(name.to_s, name&.to_sym)
      end

      def ==(other)
        other.is_a?(self.class) && other.name == name
      end

      def to_mathml_without_math_tag(_, **)
        if ENTITY.key?(name)
          xml_element("mi") << ENTITY.fetch(name)
        else
          xml_element("mi", attributes: { mathvariant: "normal" }) << LEAN.fetch(name, name.to_s)
        end
      end

      def to_latex(**)
        LATEX.fetch(name, LEAN.fetch(name, name.to_s))
      end

      def to_asciimath(**)
        ASCIIMATH.fetch(name, name.to_s)
      end

      def to_unicodemath(**)
        entity = ENTITY.fetch(name, nil)
        return Utility.html_entity_to_unicode(entity) if entity

        LEAN.fetch(name, name.to_s)
      end

      def to_omml_without_math_tag(_, **)
        omml_text
      end

      # A type name rides in an Office Math run like a symbol token.
      def insert_t_tag(_, **)
        r_tag = XmlHelper.xml_element("r", namespace: "m")
        r_tag << (XmlHelper.xml_element("t", namespace: "m") << omml_text)
        [r_tag]
      end

      def omml_text
        ENTITY.fetch(name, LEAN.fetch(name, name.to_s))
      end

      def to_html(**)
        ENTITY.fetch(name, LEAN.fetch(name, name.to_s))
      end
    end
  end
end
