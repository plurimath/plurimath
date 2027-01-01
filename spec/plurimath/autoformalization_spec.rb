# frozen_string_literal: true

require "spec_helper"
require "json"

RSpec.describe Plurimath::Autoformalization do
  describe ".normalize" do
    it "normalizes LaTeX to canonical AsciiMath, LaTeX and MathML outputs" do
      text = "\\frac{a}{b} + x^2"
      form = described_class.normalize(text, :latex)
      expect(form).to be_ok
      expect(form.notation).to eq("latex")
      expect(form.normal_form).to eq("frac(a)(b) + x^(2)")
      expect(form.outputs.keys).to eq(%w[asciimath latex mathml])
      expect(form.outputs["asciimath"]).to eq("frac(a)(b) + x^(2)")
      expect(form.outputs["latex"]).to eq("\\frac{a}{b} + x^{2}")
      expect(form.outputs["mathml"]).to include("<math").and include("<mfrac>")
      expect(form.model).to be_a(Plurimath::Math::Formula)
      expect(form.stats["bytes"]).to eq(text.bytesize)
      expect(form.stats["nodes"]).to be > 1
      expect(form.stats["depth"]).to be >= 1
      expect(form.diagnostics).to eq([])
    end

    it "is deterministic for the same input" do
      first = described_class.normalize("\\dfrac{1}{2}", :latex)
      second = described_class.normalize("\\dfrac{1}{2}", :latex)
      expect(first).to be_ok
      expect(second.to_h).to eq(first.to_h)
      expect(second.normal_form).to eq(first.normal_form)
    end

    it "canonicalizes AsciiMath input" do
      form = described_class.normalize("x^2 >= 1", :asciimath)
      expect(form).to be_ok
      expect(form.normal_form).to eq("x^(2) ge 1")
      expect(form.outputs["latex"]).to eq("x^{2} \\geq 1")
    end

    it "writes only the requested targets" do
      form = described_class.normalize("x^2", :asciimath, targets: [:latex])
      expect(form).to be_ok
      expect(form.outputs.keys).to eq(["latex"])
      expect(form.normal_form).to be_nil
      expect(form.to_h["outputs"]).to eq("latex" => "x^{2}")
    end

    it "normalizes UnitsML input and writes UnitsML MathML" do
      form = described_class.normalize("m*s^-2", :unitsml,
                                       targets: %w[asciimath unitsml])
      expect(form).to be_ok
      expect(form.outputs.keys).to eq(%w[asciimath unitsml])
      expect(form.outputs["unitsml"]).to start_with("<math")
      expect(form.outputs["asciimath"]).to include("m")
    end

    it "reports an unknown notation without raising" do
      form = described_class.normalize("x", :bogus)
      expect(form).to be_failure
      expect(form.model).to be_nil
      expect(form.outputs).to eq({})
      expect(form.stats).to be_nil
      expect(form.diagnostics.map(&:code)).to eq(["invalid_notation"])
      expect(form.to_h).to include("ok" => false, "notation" => "bogus")
    end

    it "reports a non-string notation as invalid_notation" do
      form = described_class.normalize("x", 42)
      expect(form.diagnostics.map(&:code)).to eq(["invalid_notation"])
      expect(form.to_h).to include("ok" => false, "notation" => "42")
    end

    it "reports a parse failure with offsets and cause" do
      form = described_class.normalize("\\frac{a}{", :latex)
      expect(form).to be_failure
      diagnostic = form.diagnostics.first
      expect(diagnostic.code).to eq("parse_error")
      expect(diagnostic.char_offset).to be_a(Integer)
      expect(diagnostic.byte_offset).to be_a(Integer)
      expect(diagnostic.to_h["cause"]).to be_a(String)
      expect(diagnostic.to_h.keys).to eq(
        %w[code message char_offset byte_offset category cause],
      )
      expect(form.stats).to be_nil
      expect(form.model).to be_nil
    end

    it "refuses blank input as empty_input" do
      form = described_class.normalize("   ", :latex)
      expect(form.diagnostics.map(&:code)).to eq(["empty_input"])
    end

    it "refuses non-string input as invalid_input" do
      form = described_class.normalize(nil, :latex)
      expect(form.diagnostics.map(&:code)).to eq(["invalid_input"])
    end

    it "refuses an input-only target notation" do
      form = described_class.normalize("x", :asciimath, targets: ["pma"])
      expect(form.diagnostics.map(&:code)).to eq(["unsupported_target"])
      expect(form.outputs).to eq({})
    end

    it "refuses an empty or non-string target list" do
      expect(described_class.normalize("x", :asciimath, targets: [])
        .diagnostics.map(&:code)).to eq(["invalid_option"])
      expect(described_class.normalize("x", :asciimath, targets: [123])
        .diagnostics.map(&:code)).to eq(["invalid_option"])
    end

    it "exposes its wire document" do
      form = described_class.normalize("x^2", :asciimath)
      document = form.to_h
      expect(document.keys).to eq(
        %w[schema operation ok notation normal_form outputs stats diagnostics],
      )
      expect(document).to include(
        "schema" => "plurimath.autoformalization/1",
        "operation" => "normalize", "ok" => true
      )
      expect(JSON.parse(JSON.generate(document))).to eq(document)
    end
  end

  describe ".parse_lean" do
    it "parses a theorem with variable and hypothesis binders and a by proof" do
      result = described_class.parse_lean(
        "theorem sq_pos (x : ℝ) (h : x > 0) : x ^ 2 > 0 := by sorry",
      )
      expect(result).to be_ok
      statement = result.statement
      expect(statement.kind).to eq(:theorem)
      expect(statement.name).to eq("sq_pos")
      expect(statement.binders.map(&:to_h)).to eq([
                                                    { "bracket" => "explicit", "names" => ["x"], "type" => "ℝ",
                                                      "type_tokens" => ["ℝ"], "role" => "variable" },
                                                    { "bracket" => "explicit", "names" => ["h"], "type" => "x > 0",
                                                      "type_tokens" => ["x", ">", "0"], "role" => "hypothesis" },
                                                  ])
      expect(statement.conclusion).to eq("x ^ 2 > 0")
      expect(statement.conclusion_tokens).to eq(["x", "^", "2", ">", "0"])
      expect(statement.proof_style).to eq("by")
      expect(statement.proof_present).to be(true)
      expect(statement.structure.quantifier_kinds).to eq(["forall"])
      expect(statement.structure.assumptions).to eq([%w[x > 0]])
      expect(statement.structure.claims).to eq([["x", "^", "2", ">", "0"]])
      expect(statement).to be_valid_structure
    end

    it "parses multi-name and implicit binder groups" do
      result = described_class.parse_lean(
        "theorem t (a b : ℝ) {α : Type} ⦃x : α⦄ : a + b = b + a := by ring",
      )
      expect(result).to be_ok
      binders = result.statement.binders
      expect(binders.map(&:bracket)).to eq(%i[explicit implicit strict_implicit])
      expect(binders.first.names).to eq(%w[a b])
      expect(binders[1].type_tokens).to eq(["Type"])
      expect(binders.map(&:role)).to eq(%i[variable variable variable])
      expect(result.statement.structure.quantifier_kinds).to eq(
        %w[forall forall forall forall],
      )
      expect(result.statement.structure.binder_triples.length).to eq(4)
    end

    it "parses an example with a conclusion-level universal quantifier" do
      result = described_class.parse_lean(
        "example : ∀ x : ℝ, x ^ 2 ≥ 0 := by sorry",
      )
      expect(result).to be_ok
      statement = result.statement
      expect(statement.kind).to eq(:example)
      expect(statement.name).to be_nil
      expect(statement.binders).to eq([])
      expect(statement.structure.quantifier_kinds).to eq(["forall"])
      expect(statement.structure.binders.first.to_h).to include(
        "kind" => "forall", "names" => ["x"], "type_tokens" => ["ℝ"],
      )
      expect(statement.structure.claims).to eq([["x", "^", "2", "≥", "0"]])
    end

    it "parses an existential conclusion into an exists binder" do
      result = described_class.parse_lean(
        "lemma exists_sqrt_two : ∃ x : ℝ, x ^ 2 = 2 := by sorry",
      )
      expect(result).to be_ok
      expect(result.statement.kind).to eq(:lemma)
      expect(result.statement.structure.quantifier_kinds).to eq(["exists"])
      expect(result.statement.structure.binders.first.kind).to eq(:exists)
      expect(result.statement.structure.assumptions).to eq([])
      expect(result.statement.structure.claims).to eq([["x", "^", "2", "=", "2"]])
    end

    it "records a term proof body" do
      result = described_class.parse_lean(
        "theorem rfl_eq (x : ℝ) : x = x := rfl",
      )
      expect(result).to be_ok
      expect(result.statement.proof_present).to be(true)
      expect(result.statement.proof_style).to eq("term")
    end

    it "parses a bare proposition and normalizes aliases" do
      result = described_class.parse_lean("Real.sqrt (a * b) ≥ 0")
      expect(result).to be_ok
      expect(result.statement.kind).to eq(:proposition)
      expect(result.statement.name).to be_nil
      expect(result.statement.binders).to eq([])
      expect(result.statement.conclusion_tokens).to eq(
        ["sqrt", "(", "a", "*", "b", ")", "≥", "0"],
      )
    end

    it "accepts leading imports, comments and modifiers" do
      source = "import Mathlib\n" \
               "-- leading comment\n" \
               "/- block\ncomment -/\n" \
               "private theorem t (x : ℝ) -- inline\n : x = x := by rfl"
      result = described_class.parse_lean(source)
      expect(result).to be_ok
      expect(result.statement.name).to eq("t")
      expect(result.statement.kind).to eq(:theorem)
    end

    it "refuses a def declaration as lean_unsupported" do
      result = described_class.parse_lean("def double (n : Nat) : Nat := 2 * n")
      expect(result).to be_unsupported
      expect(result.statement).to be_nil
      diagnostic = result.diagnostics.first
      expect(diagnostic.code).to eq("lean_unsupported")
      expect(diagnostic.message).to include("`def`")
      expect(diagnostic.char_offset).to eq(0)
      expect(result.to_h).to include("status" => "unsupported", "lean" => nil)
    end

    it "refuses an instance binder as lean_unsupported" do
      result = described_class.parse_lean(
        "theorem t [inst : Add ℝ] : True := by trivial",
      )
      expect(result).to be_unsupported
      expect(result.diagnostics.first.message).to include("instance binder")
    end

    it "refuses a binder default value as lean_unsupported" do
      result = described_class.parse_lean(
        "theorem t (n : Nat := 0) : n = n := by rfl",
      )
      expect(result).to be_unsupported
      expect(result.diagnostics.first.message).to include("binder default")
    end

    it "refuses unsupported Lean constructs in the conclusion" do
      {
        "theorem t : let y := 1; y = y := by sorry" => "`let`",
        "theorem t : (fun x : ℝ => x) 0 = 0 := by rfl" => "`fun`",
        "theorem t : ∑ i, i = 0 := by sorry" => "`∑`",
        "theorem t : if True then True else True := by sorry" => "`if`",
        "@[simp] theorem t : True := by trivial" => "attribute syntax",
      }.each do |source, fragment|
        result = described_class.parse_lean(source)
        expect(result).to be_unsupported, "expected #{source.inspect} unsupported"
        expect(result.diagnostics.first.code).to eq("lean_unsupported")
        expect(result.diagnostics.first.message).to include(fragment)
      end
    end

    it "refuses a binder condition outside the subset as unsupported" do
      result = described_class.parse_lean(
        "theorem t : ∀ ε > 0, ε = ε := by sorry",
      )
      expect(result).to be_unsupported
      expect(result.statement).not_to be_nil
      expect(result.diagnostics.first.code).to eq("lean_unsupported")
      expect(result.diagnostics.first.message).to include("unsupported_binder")
    end

    it "reports an unclosed bracket with char and byte offsets" do
      source = "theorem broken (x : ℝ : x = x := by rfl"
      result = described_class.parse_lean(source)
      expect(result).to be_unparseable
      expect(result.statement).to be_nil
      diagnostic = result.diagnostics.first
      expect(diagnostic.code).to eq("lean_parse_error")
      expect(diagnostic.message).to include("unclosed bracket")
      expect(diagnostic.char_offset).to eq(source.index("("))
      expect(diagnostic.byte_offset).to eq(source.index("("))
    end

    it "reports mismatched brackets" do
      result = described_class.parse_lean(
        "theorem t (x : ℝ] : x = x := by rfl",
      )
      expect(result).to be_unparseable
      expect(result.diagnostics.first.message).to include("mismatched bracket")
    end

    it "reports missing syntax pieces as lean_parse_error" do
      {
        "theorem t (x : ℝ) x = x := by rfl" => "missing `:`",
        "theorem t (x : ℝ) : := by rfl" => "missing conclusion",
        "theorem t (x : ℝ) : x = x" => "missing `:=` proof",
        "theorem t (x : ℝ) : x = x :=   " => "missing proof body",
        "theorem t (x : ℝ) : x = := by rfl" => "ends with an operator",
        "theorem t : = 1 := by rfl" => "starts with an operator",
        "x := x" => "unexpected `:=`",
        "x = (1 + 2" => "unclosed bracket",
      }.each do |source, fragment|
        result = described_class.parse_lean(source)
        expect(result).to be_unparseable, "expected #{source.inspect} unparseable"
        expect(result.diagnostics.first.code).to eq("lean_parse_error")
        expect(result.diagnostics.first.message).to include(fragment)
      end
    end

    it "reports malformed binder groups as lean_parse_error" do
      {
        "theorem t () : True := by trivial" => "empty binder group",
        "theorem t (x) : True := by trivial" => "names : type",
        "theorem t (x :) : True := by trivial" => "missing binder type",
        "theorem t (x + 1 : ℝ) : True := by trivial" => "invalid binder name",
        "theorem : True := by trivial" => "expected a declaration name",
        "example foo : True := by trivial" => "missing `:`",
      }.each do |source, fragment|
        result = described_class.parse_lean(source)
        expect(result).to be_unparseable, "expected #{source.inspect} unparseable"
        expect(result.diagnostics.first.code).to eq("lean_parse_error")
        expect(result.diagnostics.first.message).to include(fragment)
      end
    end

    it "refuses blank, non-string and unparseable input without raising" do
      expect(described_class.parse_lean("   ").diagnostics.first.code)
        .to eq("empty_input")
      expect(described_class.parse_lean(nil).diagnostics.first.code)
        .to eq("invalid_input")
      expect(described_class.parse_lean("import Mathlib\n").diagnostics.first.code)
        .to eq("lean_parse_error")
    end
  end

  describe Plurimath::Autoformalization::TokenNormalizer do
    it "unifies AsciiMath and Lean declarative spellings" do
      informal = described_class.normalize(
        "forall x in mathbb(R) , x^(2) ge 0", style: :asciimath
      )
      lean = described_class.normalize("∀ x : ℝ, x ^ 2 ≥ 0", style: :lean)
      expect(informal).to eq(["∀", "x", "∈", "ℝ", ",", "x", "^", "2", "≥", "0"])
      expect(lean).to eq(["∀", "x", ":", "ℝ", ",", "x", "^", "2", "≥", "0"])
    end

    it "rewrites frac to division and matches Lean" do
      informal = described_class.normalize(
        "frac(a + b)(2) ge sqrt(a b)", style: :asciimath
      )
      lean = described_class.normalize(
        "(a + b) / 2 ≥ Real.sqrt (a * b)", style: :lean
      )
      expected = ["(", "a", "+", "b", ")", "/", "2", "≥",
                  "sqrt", "(", "a", "*", "b", ")"]
      expect(informal).to eq(expected)
      expect(lean).to eq(expected)
    end

    it "normalizes single-argument function calls" do
      informal = described_class.normalize("abs(x) >= 0", style: :asciimath)
      lean = described_class.normalize("abs x ≥ 0", style: :lean)
      expect(informal).to eq(["abs", "x", "≥", "0"])
      expect(lean).to eq(informal)
    end

    it "unifies Greek letter spellings" do
      expect(described_class.normalize("alpha + beta", style: :asciimath))
        .to eq(["α", "+", "β"])
      expect(described_class.normalize("α + β", style: :lean))
        .to eq(["α", "+", "β"])
    end

    it "unifies connective spellings and writer placeholders" do
      expect(described_class.normalize("x hArr y", style: :asciimath))
        .to eq(["x", "↔", "y"])
      expect(described_class.normalize("x Rightarrow y", style: :asciimath))
        .to eq(["x", "→", "y"])
      expect(described_class.normalize("x ^ 2 ≥ 0 ^^ x ^ 2 ≥ 0",
                                       style: :asciimath))
        .to eq(["x", "^", "2", "≥", "0", "∧", "x", "^", "2", "≥", "0"])
      expect(described_class.normalize('x ^ 2 ≥ 0 "P{lor}" x ^ 2 ≤ 0',
                                       style: :asciimath))
        .to eq(["x", "^", "2", "≥", "0", "∨", "x", "^", "2", "≤", "0"])
    end

    it "expresses implicit multiplication explicitly on both sides" do
      expected = ["2", "*", "x", "*", "y"]
      expect(described_class.normalize("2 x y", style: :asciimath))
        .to eq(expected)
      expect(described_class.normalize("2 * x * y", style: :lean))
        .to eq(expected)
      expect(described_class.normalize("2(x+1)", style: :asciimath))
        .to eq(["2", "*", "(", "x", "+", "1", ")"])
      expect(described_class.normalize("2 * (x + 1)", style: :lean))
        .to eq(["2", "*", "(", "x", "+", "1", ")"])
      expect(described_class.normalize("9.81 m", style: :asciimath))
        .to eq(["9.81", "*", "m"])
    end

    it "accepts double-struck placeholders and mathrm wrappers" do
      expect(described_class.normalize('x in mathbb("P{RR}")', style: :asciimath))
        .to eq(["x", "∈", "ℝ"])
      expect(described_class.normalize("rm(m) * rm(s)^(- 2)",
                                       style: :asciimath))
        .to eq(["m", "*", "s", "^", "(", "-", "2", ")"])
    end
  end

  describe Plurimath::Autoformalization::StatementShape do
    it "extracts quantifier binders with comma-separated names" do
      tokens = Plurimath::Autoformalization::TokenNormalizer.normalize(
        "forall a , b in mathbb(R) , 0 le a Rightarrow 0 le b " \
        "Rightarrow frac(a + b)(2) ge sqrt(a b)",
        style: :asciimath,
      )
      shape = described_class.from_tokens(tokens)
      expect(shape).to be_valid
      expect(shape.binders.map(&:to_h)).to eq([
                                                { "kind" => "forall", "names" => %w[a b], "type_tokens" => ["ℝ"] },
                                              ])
      expect(shape.quantifier_kinds).to eq(%w[forall forall])
      expect(shape.assumptions).to eq([
                                        %w[0 ≤ a], %w[0 ≤ b]
                                      ])
      expect(shape.claims).to eq([
                                   ["(", "a", "+", "b", ")", "/", "2", "≥", "sqrt", "(", "a", "*", "b", ")"],
                                 ])
    end

    it "splits an implication chain and conjunction into assumptions and claims" do
      tokens = Plurimath::Autoformalization::TokenNormalizer.normalize(
        "∀ x ∈ ℝ, x > 0 → x ^ 2 > 0", style: :lean
      )
      shape = described_class.from_tokens(tokens)
      expect(shape).to be_valid
      expect(shape.binders.map(&:to_h)).to eq([
                                                { "kind" => "forall", "names" => ["x"], "type_tokens" => ["ℝ"] },
                                              ])
      expect(shape.assumptions).to eq([["x", ">", "0"]])
      expect(shape.claims).to eq([["x", "^", "2", ">", "0"]])
      expect(shape.claim_signatures).to eq([">"])
      expect(shape.assumption_signatures).to eq([">"])
    end

    it "splits top-level conjunction and keeps inner parentheses significant" do
      shape = described_class.from_tokens(
        Plurimath::Autoformalization::TokenNormalizer.normalize(
          "x = 1 ∧ (y = 2 ∨ y = 3)", style: :lean
        ),
      )
      expect(shape).to be_valid
      expect(shape.claims.length).to eq(2)
      expect(shape.claims.first).to eq(["x", "=", "1"])
      expect(shape.claims.last).to eq(["y", "=", "2", "∨", "y", "=", "3"])
      nested = described_class.from_tokens(
        Plurimath::Autoformalization::TokenNormalizer.normalize(
          "(a + b) * c = 1", style: :lean
        ),
      )
      expect(nested.claims.first).to eq(
        ["(", "a", "+", "b", ")", "*", "c", "=", "1"],
      )
    end

    it "records unsupported binder segments as issues" do
      shape = described_class.from_tokens(
        Plurimath::Autoformalization::TokenNormalizer.normalize(
          "∀ ε > 0, ε = ε", style: :lean
        ),
      )
      expect(shape).not_to be_valid
      expect(shape.issues).to include("unsupported_binder")
    end

    it "records a dangling quantifier as an empty claim issue" do
      shape = described_class.from_tokens(["∀", "x", ":", "ℝ", ","])
      expect(shape).not_to be_valid
      expect(shape.issues).to include("empty_claim")
    end

    it "accepts a bare atom as one claim" do
      shape = described_class.from_tokens(["P"])
      expect(shape).to be_valid
      expect(shape.claims).to eq([["P"]])
      expect(shape.claim_signatures).to eq(["atom"])
    end
  end

  describe ".align" do
    let(:lean_sq) { "theorem sq_nonneg (x : ℝ) : x ^ 2 ≥ 0 := by sorry" }

    it "reports an aligned pair with all nine checks passing in order" do
      report = described_class.align(
        "\\forall x \\in \\mathbb{R}, x^2 \\ge 0", lean_sq,
        notation: :latex
      )
      expect([report.aligned?, report.misaligned?, report.unparseable?,
              report.unsupported?]).to eq([true, false, false, false])
      expect(report.checks.map { |check| [check.name, check.status] }).to eq(
        Plurimath::Autoformalization::Alignment::CHECK_NAMES
          .map { |name| [name, :pass] },
      )
      expect([report.differences, report.diagnostics]).to eq([[], []])
      expect(report.check("binder_alignment")).to be_pass
      expect(report.normalized_informal).to eq(
        "forall x in mathbb(R) , x^(2) ge 0",
      )
      expect(report.lean).to be_a(Plurimath::Autoformalization::LeanStatement)
      expect(report.lean.name).to eq("sq_nonneg")
      expect(report.normal_form).to be_a(Plurimath::Autoformalization::NormalForm)
    end

    it "returns the same report for the same inputs" do
      first = described_class.align("\\forall x \\in \\mathbb{R}, x^2 \\ge 0",
                                    lean_sq, notation: :latex)
      second = described_class.align("\\forall x \\in \\mathbb{R}, x^2 \\ge 0",
                                     lean_sq, notation: :latex)
      expect(second.to_h).to eq(first.to_h)
      expect(JSON.parse(JSON.generate(first.to_h))).to eq(first.to_h)
    end

    it "exposes the required report document fields" do
      report = described_class.align(
        "\\forall x \\in \\mathbb{R}, x^2 \\ge 0", lean_sq,
        notation: :latex
      )
      document = report.to_h
      expect(document).to include(
        "schema" => "plurimath.autoformalization/1",
        "operation" => "align", "status" => "aligned", "aligned" => true
      )
      expect(document.keys).to eq(
        %w[schema operation status aligned informal lean checks differences
           diagnostics],
      )
      expect(document["informal"].keys).to eq(
        %w[notation text normal_form normalized stats],
      )
      expect(document["informal"]["notation"]).to eq("latex")
      expect(document["informal"]["normal_form"]).to eq(
        "forall x in mathbb(R) , x^(2) ge 0",
      )
      expect(document["informal"]["normalized"].keys).to eq(
        %w[asciimath latex mathml],
      )
      expect(document["lean"]).to include(
        "kind" => "theorem", "name" => "sq_nonneg",
      )
      expect(document["checks"].map { |check| check["name"] }).to eq(
        Plurimath::Autoformalization::Alignment::CHECK_NAMES,
      )
    end

    it "treats implicit universal binders as compatible with Lean declaration binders" do
      report = described_class.align(
        "a + b = b + a",
        "theorem add_comm (a b : ℝ) : a + b = b + a := by ring",
        notation: :latex,
      )
      expect(report).to be_aligned
      binder_check = report.check("binder_alignment")
      expect(binder_check).to be_skipped
      expect(binder_check.details["reason"]).to eq("no_informal_binders")
      connective = report.check("connective_structure")
      expect(connective.details["quantifiers_compatible"]).to be(true)
    end

    it "always records the AsciiMath normal form even when targets omit it" do
      report = described_class.align(
        "a + b = b + a",
        "theorem add_comm (a b : ℝ) : a + b = b + a := by ring",
        notation: :latex, targets: ["latex"],
      )
      expect(report).to be_aligned
      expect(report.to_h["informal"]["normalized"].keys).to eq(
        %w[latex asciimath],
      )
      expect(report.normalized_informal).to eq("a + b = b + a")
    end

    it "reports a relation mismatch and skips the shadow checks" do
      report = described_class.align(
        "\\forall x \\in \\mathbb{R}, x^2 \\ge 0",
        "theorem sq_positive (x : ℝ) : x ^ 2 > 0 := by sorry",
        notation: :latex,
      )
      expect(report).to be_misaligned
      expect(report.check("connective_structure")).to be_fail
      expect(report.check("normal_form_comparison")).to be_fail
      expect(report.check("forward_shadow")).to be_skipped
      expect(report.check("backward_shadow")).to be_skipped
      expect(report.check("forward_shadow").details["reason"]).to eq(
        "no_common_connective_structure",
      )
      codes = report.differences.map(&:code)
      expect(codes).to include("connective_missing_in_lean",
                               "connective_missing_in_informal",
                               "normal_form_claim_mismatch")
    end

    it "reports both shadow directions failing when a constant differs" do
      report = described_class.align(
        "\\forall x \\in \\mathbb{R}, x^2 \\ge 0",
        "theorem sq_ge_one (x : ℝ) : x ^ 2 ≥ 1 := by sorry",
        notation: :latex,
      )
      expect(report).to be_misaligned
      expect(report.check("forward_shadow")).to be_fail
      expect(report.check("backward_shadow")).to be_fail
      codes = report.differences.map(&:code)
      expect(codes).to include("claim_missing_in_lean",
                               "claim_missing_in_informal",
                               "operand_missing_in_lean",
                               "operand_missing_in_informal")
    end

    it "reports asymmetric shadow failures for a dropped conjunct" do
      report = described_class.align(
        "x^2 \\ge 0 \\land x^2 + 1 \\ge 1",
        "theorem first (x : ℝ) : x ^ 2 ≥ 0 := by sorry",
        notation: :latex,
      )
      expect(report).to be_misaligned
      expect(report.check("forward_shadow")).to be_fail
      expect(report.check("backward_shadow")).to be_pass
      expect(report.differences.map(&:code)).to include("claim_missing_in_lean")
    end

    it "reports asymmetric shadow failures for an added conjunct" do
      report = described_class.align(
        "x^2 \\ge 0",
        "theorem both (x : ℝ) : x ^ 2 ≥ 0 ∧ x ^ 2 + 1 ≥ 1 := by sorry",
        notation: :latex,
      )
      expect(report).to be_misaligned
      expect(report.check("forward_shadow")).to be_pass
      expect(report.check("backward_shadow")).to be_fail
      expect(report.differences.map(&:code)).to include(
        "claim_missing_in_informal",
      )
    end

    it "reports a hypothesis mismatch on connective structure" do
      report = described_class.align(
        "\\forall x \\in \\mathbb{R}, x > 0 \\Rightarrow x^2 \\ge 0",
        "theorem sq_nonneg (x : ℝ) : x ^ 2 ≥ 0 := by sorry",
        notation: :latex,
      )
      expect(report).to be_misaligned
      expect(report.check("connective_structure")).to be_fail
      expect(report.differences.map(&:code)).to include(
        "assumption_count_mismatch", "connective_missing_in_lean",
        "normal_form_assumption_missing_in_lean"
      )
    end

    it "refuses an empty target list as invalid_option" do
      report = described_class.align(
        "x = x", "theorem t (x : ℝ) : x = x := by rfl",
        notation: :latex, targets: []
      )
      expect(report).to be_unsupported
      expect(report.diagnostics.map(&:code)).to eq(["invalid_option"])
    end

    it "reports an unknown informal notation as unsupported" do
      report = described_class.align(
        "x = x", "theorem t (x : ℝ) : x = x := by rfl", notation: :bogus
      )
      expect(report).to be_unsupported
      expect(report.diagnostics.map(&:code)).to eq(["invalid_notation"])
      expect(report.check("informal_normalization")).to be_fail
      expect(report.check("lean_parse")).to be_pass
      expect(report.check("binder_alignment").details["reason"]).to eq(
        "informal_unavailable",
      )
      expect(report.normalized_informal).to be_nil
    end

    it "reports an unparseable informal statement" do
      report = described_class.align(
        "\\frac{a}{", lean_sq, notation: :latex
      )
      expect(report).to be_unparseable
      expect(report.diagnostics.map(&:code)).to eq(["parse_error"])
      expect(report.check("informal_normalization")).to be_fail
      expect(report.lean).not_to be_nil
      expect(report.to_h["informal"]["normal_form"]).to be_nil
      expect(report.to_h["informal"]["normalized"]).to be_nil
    end

    it "reports an unparseable Lean statement" do
      report = described_class.align(
        "x = x", "theorem broken (x : ℝ : x = x := by rfl",
        notation: :latex
      )
      expect(report).to be_unparseable
      expect(report.diagnostics.map(&:code)).to eq(["lean_parse_error"])
      expect(report.check("informal_normalization")).to be_pass
      expect(report.check("lean_parse")).to be_fail
      expect(report.lean).to be_nil
      expect(report.to_h["lean"]).to be_nil
    end

    it "reports an unsupported Lean declaration" do
      report = described_class.align(
        "x = x", "def double (n : Nat) : Nat := 2 * n", notation: :latex
      )
      expect(report).to be_unsupported
      expect(report.diagnostics.map(&:code)).to eq(["lean_unsupported"])
      expect(report.check("lean_parse")).to be_skipped
      expect(report.check("binder_alignment").details["reason"]).to eq(
        "lean_unavailable",
      )
    end

    it "reports a UnitsML unit expression as unsupported for statement alignment" do
      report = described_class.align(
        "m*s^-2", "theorem accel (a : ℝ) : a = a := by sorry",
        notation: :unitsml
      )
      expect(report).to be_unsupported
      expect(report.diagnostics.map(&:code)).to eq(
        ["unsupported_unit_expression"],
      )
      expect(report.check("informal_normalization")).to be_pass
      expect(report.check("lean_parse")).to be_pass
      expect(report.check("binder_alignment").details["reason"]).to eq(
        "unsupported_unit_expression",
      )
      expect(report.to_h["informal"]["normal_form"]).to include("rm(m)")
    end
  end

  describe Plurimath::Autoformalization::Request do
    def request(document)
      described_class.call(JSON.generate(document))
    end

    def document(operation, fields)
      {
        "schema" => "plurimath.autoformalization/1",
        "operation" => operation,
      }.merge(fields)
    end

    it "answers a normalize request with canonical sorted-key JSON" do
      wire = request(document("normalize",
                             "text" => "x^2", "notation" => "asciimath"))
      response = JSON.parse(wire)
      expect(response.keys).to eq(%w[error ok operation result schema])
      expect(response).to include(
        "schema" => "plurimath.autoformalization/1",
        "operation" => "normalize", "ok" => true, "error" => nil
      )
      expect(response["result"].keys).to eq(
        %w[diagnostics normal_form notation outputs stats],
      )
      expect(response["result"]["normal_form"]).to eq("x^(2)")
      expect(wire).to start_with('{"error":null,"ok":true,"operation":"normalize","result":')
      expect(described_class.call(JSON.generate(
                                    document("normalize", "text" => "x^2", "notation" => "asciimath"),
                                  ))).to eq(wire)
    end

    it "forwards normalize targets and reports unsupported targets" do
      wire = request(document("normalize",
                              "text" => "x^2", "notation" => "asciimath",
                              "targets" => ["latex"]))
      result = JSON.parse(wire)["result"]
      expect(result["outputs"].keys).to eq(["latex"])
      expect(result["normal_form"]).to be_nil

      bad = JSON.parse(request(document("normalize",
                                        "text" => "x^2",
                                        "notation" => "asciimath",
                                        "targets" => ["pma"])))
      expect(bad["ok"]).to be(false)
      expect(bad["error"]).to be_nil
      expect(bad["result"]["diagnostics"].first["code"]).to eq(
        "unsupported_target",
      )
    end

    it "answers a parse_lean request" do
      response = JSON.parse(request(document(
                                      "parse_lean", "lean" => "theorem t (x : ℝ) : x = x := by rfl"
                                    )))
      expect(response).to include("operation" => "parse_lean", "ok" => true)
      expect(response["result"]["status"]).to eq("parsed")
      expect(response["result"]["lean"]).to include(
        "kind" => "theorem", "name" => "t",
      )
      expect(response["result"]["diagnostics"]).to eq([])
    end

    it "reports parse and unsupported Lean results with ok false" do
      bad = JSON.parse(request(document("parse_lean", "lean" => "def f := 1")))
      expect(bad["ok"]).to be(false)
      expect(bad["error"]).to be_nil
      expect(bad["result"]["status"]).to eq("unsupported")
      expect(bad["result"]["diagnostics"].first["code"]).to eq(
        "lean_unsupported",
      )
    end

    it "answers an align request with ok reflecting the alignment status" do
      aligned = JSON.parse(request(document(
                                     "align",
        "informal" => "\\forall x \\in \\mathbb{R}, x^2 \\ge 0",
        "notation" => "latex",
        "lean" => "theorem sq (x : ℝ) : x ^ 2 ≥ 0 := by sorry",
                                   )))
      expect(aligned).to include("operation" => "align", "ok" => true)
      expect(aligned["result"]["status"]).to eq("aligned")
      expect(aligned["result"]["checks"].length).to eq(9)

      misaligned = JSON.parse(request(document(
                                        "align",
        "informal" => "\\forall x \\in \\mathbb{R}, x^2 \\ge 0",
        "notation" => "latex",
        "lean" => "theorem sq (x : ℝ) : x ^ 2 > 0 := by sorry",
                                      )))
      expect(misaligned["ok"]).to be(false)
      expect(misaligned["error"]).to be_nil
      expect(misaligned["result"]["status"]).to eq("misaligned")
    end

    it "matches the direct API result" do
      fields = { "text" => "frac(a)(b)", "notation" => "asciimath" }
      response = JSON.parse(request(document("normalize", fields)))
      direct = Plurimath::Autoformalization.normalize(
        "frac(a)(b)", :asciimath
      ).to_h.except("schema", "operation", "ok")
      expect(response["result"]).to eq(direct)
    end

    it "refuses malformed request envelopes with invalid_request" do
      cases = {
        "{" => "not valid JSON",
        "[]" => "must be a JSON object",
        JSON.generate("schema" => "other", "operation" => "normalize") =>
          "request schema must be",
        JSON.generate("schema" => "plurimath.autoformalization/1",
                      "operation" => "bogus") => "operation must be one of",
        JSON.generate("schema" => "plurimath.autoformalization/1") =>
          "operation must be one of",
        JSON.generate("schema" => "plurimath.autoformalization/1",
                      "operation" => "align", "informal" => "x",
                      "notation" => "latex") => "missing request field",
        JSON.generate("schema" => "plurimath.autoformalization/1",
                      "operation" => "parse_lean", "lean" => "x = x",
                      "extra" => 1) => "unknown request field",
      }
      cases.each do |json, fragment|
        response = JSON.parse(described_class.call(json))
        expect(response).to include(
          "schema" => "plurimath.autoformalization/1",
          "operation" => nil, "ok" => false, "result" => nil
        )
        expect(response["error"]["code"]).to eq("invalid_request")
        expect(response["error"]["message"]).to include(fragment)
      end
      non_string = JSON.parse(described_class.call(42))
      expect(non_string["error"]["message"]).to include("JSON string")
    end
  end
end
