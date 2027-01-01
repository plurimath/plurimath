# frozen_string_literal: true

require "spec_helper"

# The :lean notation (docs/proof-interchange.adoc): the Lean 4 statement
# subset, its presentation and OpenMath mappings, and the Lean writer.
RSpec.describe Plurimath::Lean do
  def parse(text)
    Plurimath::Math.parse(text, :lean)
  end

  def statement(text)
    parse(text).value.first
  end

  def token_classes(formula)
    formula.value.map { |node| node.class.name.split("::").last }
  end

  it "is a valid input and output type with a warm sample" do
    expect(Plurimath::Math::VALID_TYPES).to include(lean: described_class)
    expect(Plurimath::Math::WARM_SAMPLES).to have_key(:lean)
    sample = Plurimath::Math::WARM_SAMPLES.fetch(:lean)
    expect { Plurimath::Math.parse(sample, :lean).to_mathml }.not_to raise_error
  end

  describe "declarations" do
    it "parses a theorem with explicit binders into a Statement" do
      stmt = statement("theorem add_comm (a b : Nat) : a + b = b + a := by sorry")
      expect(stmt).to be_a(Plurimath::Lean::Statement)
      expect([stmt.kind, stmt.name, stmt.body]).to eq([:theorem, "add_comm", "by sorry"])
      binder = stmt.binders.first
      expect(binder.bracket).to eq(:explicit)
      expect(binder.names).to eq(%w[a b])
      expect(binder.type.value).to eq([Plurimath::Lean::TypeName.new(:nat)])
      expect(token_classes(stmt.statement)).to eq(
        %w[Symbol Plus Symbol Equal Symbol Plus Symbol],
      )
    end

    it "writes the theorem back to Lean" do
      text = "theorem add_comm (a b : Nat) : a + b = b + a := by sorry"
      expect(parse(text).to_lean).to eq(text)
    end

    it "renders a theorem as a quantified statement in the presentation formats" do
      formula = parse("theorem add_comm (a b : Nat) : a + b = b + a := by sorry")
      expect(formula.to_latex).to include("\\forall", "\\mathbb{N}", "a + b = b + a")
      expect(formula.to_mathml).to include("&#x2200;", "&#x2115;", "<mo>=</mo>")
      expect(formula.to_asciimath).to include("forall")
      expect(formula.to_unicodemath).to include("∀")
      expect(formula.to_omml).not_to be_empty
      expect(formula.to_html).not_to be_empty
    end

    it "parses implicit, strict-implicit, instance and anonymous binders" do
      stmt = statement(
        "theorem typed {α : Type} [inst : Inhabited α] {{x : Nat}} (h : x = x) : x = x := by rfl",
      )
      expect(stmt.binders.map(&:bracket)).to eq(
        %i[implicit instance strict_implicit explicit],
      )
      expect(stmt.binders.map(&:names)).to eq([["α"], ["inst"], ["x"], ["h"]])
      expect(stmt.binders.first.type.value).to eq([Plurimath::Lean::TypeName.new(:type)])
      expect(stmt.binders[1].type.value.first).to be_a(Plurimath::Lean::Application)

      anon = statement("theorem anon [Inhabited α] : α = α := by rfl")
      expect(anon.binders.first.bracket).to eq(:instance)
      expect(anon.binders.first.names).to eq([])
      expect(anon.binders.first.type.value.first).to be_a(Plurimath::Lean::Application)
    end

    it "parses a def body as an expression and writes it back" do
      text = "def double (n : Nat) : Nat := n + n"
      stmt = statement(text)
      expect(stmt.kind).to eq(:def)
      expect(stmt.body).to eq("n + n")
      expect(token_classes(stmt.definition)).to eq(%w[Symbol Plus Symbol])
      expect(parse(text).to_lean).to eq(text)
      expect(parse(text).to_latex).to include("\\forall", "double", "n + n")
    end

    it "keeps an opaque def body when it is outside the expression subset" do
      text = "def choose (n : Nat) : Nat := by omega"
      stmt = statement(text)
      expect(stmt.definition).to be_nil
      expect(stmt.body).to eq("by omega")
      expect(parse(text).to_lean).to eq(text)
    end

    it "parses an example with no name and writes sorry for its proof" do
      stmt = statement("example (x : Int) : x + 0 = x := by simp")
      expect(stmt.kind).to eq(:example)
      expect(stmt.name).to be_nil
      expect(stmt.body).to eq("by simp")
      expect(parse("example (x : Int) : x + 0 = x := by simp").to_lean)
        .to eq("example (x : Int) : x + 0 = x := by sorry")
    end

    it "replaces a proof body with sorry unless preserve is requested" do
      formula = parse("theorem t (x : Nat) : x = x := by rfl")
      expect(formula.to_lean).to eq("theorem t (x : Nat) : x = x := by sorry")
      expect(formula.to_lean(proof: :preserve)).to eq("theorem t (x : Nat) : x = x := by rfl")
    end

    it "keeps imports and namespaces" do
      source = <<~LEAN.chomp
        import Mathlib
        namespace Demo
        theorem t (x : Nat) : x = x := by rfl
        end Demo
      LEAN
      formula = parse(source)
      stmt = formula.value.first
      expect(stmt.imports).to eq(["Mathlib"])
      expect(stmt.namespace).to eq("Demo")
      expect(formula.to_lean(proof: :preserve)).to eq(
        "import Mathlib\nnamespace Demo\ntheorem t (x : Nat) : x = x := by rfl\nend Demo",
      )
      expect(formula.to_lean(include_imports: false, proof: :preserve))
        .to eq("namespace Demo\ntheorem t (x : Nat) : x = x := by rfl\nend Demo")
    end

    it "parses and writes multiple declarations" do
      source = "def a (n : Nat) : Nat := n\ndef b (n : Nat) : Nat := n"
      formula = parse(source)
      expect(formula.value.map(&:name)).to eq(%w[a b])
      expect(formula.to_lean).to eq(source)
    end

    it "skips comments and modifiers and ignores open and set_option" do
      source = <<~LEAN.chomp
        -- line comment
        open Nat
        set_option maxHeartbeats 400000
        private theorem t /- inline -/ (x : Nat) : x = x := by rfl
      LEAN
      stmt = statement(source)
      expect(stmt.name).to eq("t")
      expect(stmt.body).to eq("by rfl")
    end
  end

  describe "expressions" do
    it "parses a forall into a Quantifier node and writes it back" do
      formula = parse("∀ x : Nat, x = x")
      quantifier = formula.value.first
      expect(quantifier).to be_a(Plurimath::Lean::Quantifier)
      expect(quantifier.kind).to eq(:forall)
      expect(quantifier.binders.first.bracket).to eq(:bare)
      expect(quantifier.binders.first.names).to eq(["x"])
      expect(formula.to_lean).to eq("∀ x : Nat, x = x")
      expect(formula.to_latex).to include("\\forall", "\\mathbb{N}")
      expect(formula.to_mathml).to include("&#x2200;")
    end

    it "parses exists, lambda, connectives and application" do
      formula = parse("∀ n : Nat, P n → (Q n ∧ ¬ R n)")
      expect(formula.to_lean).to eq("∀ n : Nat, P n → (Q n ∧ ¬ R n)")
      expect(formula.to_openmath).to include("quant1", "forall", "logic1", "implies")
      exist = parse("∃ x : Int, x < 0")
      expect(exist.value.first.kind).to eq(:exists)
      expect(exist.to_lean).to eq("∃ x : Int, x < 0")
      iff = parse("p ↔ q")
      expect(iff.to_lean).to eq("p ↔ q")
      lambda = parse("fun x : Nat => x + 1")
      expect(lambda.value.first.kind).to eq(:lambda)
      expect(lambda.to_lean).to eq("fun x : Nat => x + 1")
      app = parse("f x y")
      expect(app.value.first).to be_a(Plurimath::Lean::Application)
      expect(app.to_lean).to eq("f x y")
    end

    it "parses precedence and parentheses" do
      expect(parse("a + b * c").to_lean).to eq("a + b * c")
      expect(parse("(a + b) * c").to_lean).to eq("(a + b) * c")
      expect(parse("x ^ 2").to_lean).to eq("x ^ 2")
      expect(parse("¬ p ∧ q").to_lean).to eq("¬ p ∧ q")
    end

    it "maps type and universe names" do
      {
        "Nat" => ["\\mathbb{N}", "&#x2115;", "setname1", "N"],
        "Int" => ["\\mathbb{Z}", "&#x2124;", "setname1", "Z"],
        "Real" => ["\\mathbb{R}", "&#x211d;", "setname1", "R"],
        "Prop" => ["\\mathrm{Prop}", "Prop", "OMV", "Prop"],
        "Type" => ["\\mathrm{Type}", "Type", "OMV", "Type"],
      }.each do |type, (latex, mathml, openmath, name)|
        formula = parse("∀ x : #{type}, x = x")
        expect(formula.to_latex).to include(latex)
        expect(formula.to_mathml).to include(mathml)
        expect(formula.to_openmath).to include(openmath, %(name="#{name}"))
      end
    end
  end

  describe "OpenMath" do
    it "encodes a theorem as a typed OMBIND and reads it back" do
      formula = parse("theorem refl (x : Nat) : x = x := by sorry")
      xml = formula.to_openmath
      expect(xml).to include("OMBIND", "quant1", "forall", "OMATTR", "sts", "setname1")
      expect(xml).to include("relation1", "eq")

      parsed = Plurimath::Math.parse(xml, :openmath)
      expect(parsed.value.first).to be_a(Plurimath::Lean::Quantifier)
      expect(parsed.to_lean).to eq("∀ x : Nat, x = x")
    end

    it "reads quant1 binders with logic connectives" do
      xml = '<OMOBJ xmlns="http://www.openmath.org/OpenMath"><OMBIND>' \
            '<OMS cd="quant1" name="forall"/><OMBVAR><OMV name="x"/></OMBVAR>' \
            '<OMA><OMS cd="logic1" name="equivalent"/><OMV name="P"/><OMV name="Q"/></OMA>' \
            "</OMBIND></OMOBJ>"
      formula = Plurimath::Math.parse(xml, :openmath)
      expect(formula.to_lean).to eq("∀ x, P ↔ Q")
    end

    it "round-trips a logical theorem through OpenMath" do
      formula = parse("theorem imp (p q : Prop) : p ∧ q → p := by sorry")
      xml = formula.to_openmath
      expect(xml).to include("logic1", "and", "implies")
      parsed = Plurimath::Math.parse(xml, :openmath)
      expect(parsed.to_lean).to include("∧", "→")
    end
  end

  describe "writing Lean from other notations" do
    it "maps a LaTeX quantified formula to Lean" do
      formula = Plurimath::Math.parse("\\forall x : \\mathbb{N}, x = x", :latex)
      expect(formula.to_lean).to eq("∀ x : Nat, x = x")
      expect(formula.to_lean(kind: :theorem, name: "refl"))
        .to eq("theorem refl : ∀ x : Nat, x = x := by sorry")
    end

    it "maps rendered MathML back to a Lean statement" do
      mathml = parse("theorem add_comm (a b : Nat) : a + b = b + a := by sorry").to_mathml
      lean = Plurimath::Math.parse(mathml, :mathml).to_lean
      expect(lean).to include("∀", "Nat", "a + b = b + a")
    end

    it "refuses a Formula with no Lean spelling" do
      formula = Plurimath::Math.parse("sum_(i=1)^n i", :asciimath)
      expect { formula.to_lean }.to raise_error(Plurimath::Lean::UnsupportedError)
    end
  end

  describe "model round-trip and errors" do
    it "round-trips a Statement through JSON" do
      formula = parse("theorem add_comm (a b : Nat) : a + b = b + a := by sorry")
      expect(Plurimath::Math::Formula.from_json(formula.to_json)).to eq(formula)
    end

    it "refuses malformed and out-of-subset Lean with ParseError" do
      ["theorem foo (x : Nat : x = x", "structure Foo where"]
        .each do |source|
          expect { parse(source) }.to raise_error(Plurimath::Math::ParseError)
        end
      # A declaration without a proof body is accepted as a statement.
      expect(parse("theorem a : x = x\ntheorem b : y = y").value.size).to eq(2)
    end

    it "takes no locale option" do
      expect { Plurimath::Math.parse("x = x", :lean, locale: :fr) }
        .to raise_error(Plurimath::Math::ParseOptionError)
    end
  end

  describe "CLI" do
    it "converts Lean declarations to LaTeX" do
      require "plurimath/cli"
      expect do
        Plurimath::Cli.start(
          ["convert", "-i", "theorem t (x : Nat) : x = x := by sorry",
           "-f", "lean", "-t", "latex"],
        )
      end.to output(/\\forall/).to_stdout
    end
  end
end
