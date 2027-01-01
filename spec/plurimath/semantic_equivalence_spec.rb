# frozen_string_literal: true

require "spec_helper"

# Parses each distinct input once for the whole spec file, so examples in
# different groups share the work of the notation parsers.
module SemanticEquivalenceFixtures
  @cache = {}

  class << self
    def formula(text, notation)
      @cache[[text, notation]] ||= Plurimath::Math.parse(text, notation)
    end
  end
end

RSpec.describe Plurimath::Semantic do
  def parse_formula(text, notation)
    SemanticEquivalenceFixtures.formula(text, notation)
  end

  def canonical(value, profile)
    described_class.canonical_form(value, profile: profile)
  end

  def equivalent?(left, right, profile)
    described_class.equivalent?(left, right, profile: profile)
  end

  def diff(left, right, profile)
    described_class.diff(left, right, profile: profile)
  end

  describe "structural profile" do
    it "compares the same model structure across notations" do
      asciimath = parse_formula("a+b", :asciimath)
      latex = parse_formula("a+b", :latex)
      mathml = parse_formula(
        '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
        "<mi>a</mi><mo>+</mo><mi>b</mi></math>", :mathml
      )
      openmath = parse_formula(
        '<OMOBJ xmlns="http://www.openmath.org/OpenMath" version="2.0">' \
        '<OMA><OMS cd="arith1" name="plus"/><OMV name="a"/>' \
        "<OMV name=\"b\"/></OMA></OMOBJ>", :openmath
      )
      expect(equivalent?(asciimath, latex, :structural)).to be(true)
      expect(equivalent?(asciimath, mathml, :structural)).to be(true)
      expect(equivalent?(asciimath, openmath, :structural)).to be(true)
    end

    it "compares fractions across notations that build a Frac node" do
      latex = parse_formula("\\frac{a}{b}", :latex)
      asciimath = parse_formula("a/b", :asciimath)
      mathml = parse_formula(
        '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
        "<mfrac><mi>a</mi><mi>b</mi></mfrac></math>", :mathml
      )
      expect(equivalent?(latex, asciimath, :structural)).to be(true)
      expect(equivalent?(latex, mathml, :structural)).to be(true)
    end

    it "keeps a LaTeX slash distinct from a Frac under structural" do
      frac = parse_formula("\\frac{a}{b}", :latex)
      slash = parse_formula("a/b", :latex)
      expect(equivalent?(frac, slash, :structural)).to be(false)
    end

    it "ignores non-semantic metadata within the model" do
      a = Plurimath::Math::Symbols::Symbol.new("a")
      b = Plurimath::Math::Symbols::Symbol.new("b")
      plain = Plurimath::Math::Formula.new(
        [a, Plurimath::Math::Symbols::Plus.new, b],
      )
      styled_a = Plurimath::Math::Symbols::Symbol.new(
        "a", options: { mathvariant: "italic" }
      )
      styled = Plurimath::Math::Formula.new(
        [styled_a, Plurimath::Math::Symbols::Plus.new, b],
        input_string: "a + b",
        options: { display: true },
      )
      expect(equivalent?(plain, styled, :structural)).to be(true)
    end

    it "ignores the MathML intent metadata wrapper" do
      plain = parse_formula("a+b", :latex)
      intended = parse_formula(
        '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
        '<mrow intent="foo:bar(a, $b)"><mi arg="a">a</mi>' \
        '<mo arg="op">+</mo><mi arg="b">b</mi></mrow></math>', :mathml
      )
      expect(equivalent?(plain, intended, :structural)).to be(true)
    end

    it "unifies symbol classes that render the same glyph" do
      x = Plurimath::Math::Symbols::Symbol.new("x")
      y = Plurimath::Math::Symbols::Symbol.new("y")
      le = Plurimath::Math::Formula.new(
        [x, Plurimath::Math::Symbols::Le.new, y],
      )
      leq = Plurimath::Math::Formula.new(
        [x, Plurimath::Math::Symbols::Leq.new, y],
      )
      generic_plus = Plurimath::Math::Formula.new(
        [x, Plurimath::Math::Symbols::Symbol.new("+"), y],
      )
      typed_plus = Plurimath::Math::Formula.new(
        [x, Plurimath::Math::Symbols::Plus.new, y],
      )
      expect(equivalent?(le, leq, :structural)).to be(true)
      expect(equivalent?(generic_plus, typed_plus, :structural)).to be(true)
    end

    it "keeps grouping and operand order" do
      grouped = parse_formula("(a+b)", :asciimath)
      plain = parse_formula("a+b", :asciimath)
      expect(equivalent?(grouped, plain, :structural)).to be(false)
      expect(equivalent?(parse_formula("a+b+c", :asciimath),
                         parse_formula("c+b+a", :asciimath),
                         :structural)).to be(false)
      expect(equivalent?(parse_formula("a*(b*c)", :asciimath),
                         parse_formula("(a*b)*c", :asciimath),
                         :structural)).to be(false)
    end

    it "keeps a binomial distinct from a fraction" do
      a = Plurimath::Math::Symbols::Symbol.new("a")
      b = Plurimath::Math::Symbols::Symbol.new("b")
      frac = Plurimath::Math::Formula.new(
        [Plurimath::Math::Function::Frac.new(a, b)],
      )
      binomial = Plurimath::Math::Formula.new(
        [Plurimath::Math::Function::Frac.new(a, b, choose: true)],
      )
      expect(equivalent?(frac, binomial, :structural)).to be(false)
    end

    it "renders a deterministic structural canonical form" do
      expect(canonical(["a+b", :asciimath], :structural))
        .to eq('row(a, sym("+"), b)')
    end
  end

  describe "alpha profile" do
    it "renames bound summation and product variables" do
      sum_latex = parse_formula("\\sum_{i=1}^{n} i", :latex)
      sum_ascii = parse_formula("sum_(j=1)^n j", :asciimath)
      prod_latex = parse_formula("\\prod_{k=1}^{n} a_k", :latex)
      prod_ascii = parse_formula("prod_(j=1)^n a_j", :asciimath)
      expect(equivalent?(sum_latex, sum_ascii, :alpha)).to be(true)
      expect(equivalent?(prod_latex, prod_ascii, :alpha)).to be(true)
    end

    it "keeps free variables distinct from bound ones" do
      bound = parse_formula("\\sum_{i=1}^{n} i", :latex)
      free = parse_formula("sum_(j=1)^n i", :asciimath)
      expect(equivalent?(bound, free, :alpha)).to be(false)
    end

    it "binds the index of a membership subscript" do
      left = parse_formula("sum_(i in A) i", :asciimath)
      right = parse_formula("sum_(j in A) j", :asciimath)
      other = parse_formula("sum_(j in A) i", :asciimath)
      expect(equivalent?(left, right, :alpha)).to be(true)
      expect(equivalent?(left, other, :alpha)).to be(false)
    end

    it "adopts the sibling body MathML leaves outside the n-ary node" do
      latex = parse_formula("\\sum_{i=1}^{n} i", :latex)
      mathml = parse_formula(
        '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
        "<munderover><mo>&#x2211;</mo><mrow><mi>i</mi><mo>=</mo>" \
        "<mn>1</mn></mrow><mi>n</mi></munderover><mi>i</mi></math>",
        :mathml,
      )
      expect(equivalent?(latex, mathml, :alpha)).to be(true)
    end

    it "renames nested bound variables without collision" do
      left = parse_formula(
        "\\sum_{i=1}^{n} \\sum_{j=1}^{m} (i+j)", :latex
      )
      right = parse_formula(
        "\\sum_{a=1}^{n} \\sum_{b=1}^{m} (a+b)", :latex
      )
      expect(equivalent?(left, right, :alpha)).to be(true)
      expect(canonical(left, :alpha)).to include("$0")
      expect(canonical(left, :alpha)).to include("$1")
    end

    it "renames integral differential variables" do
      latex = parse_formula("\\int_0^1 x\\,dx", :latex)
      ascii = parse_formula("int_0^1 y dy", :asciimath)
      other = parse_formula("int_0^1 y dx", :asciimath)
      expect(equivalent?(latex, ascii, :alpha)).to be(true)
      expect(equivalent?(latex, other, :alpha)).to be(false)
    end

    it "renames the differential of a MathML integral" do
      latex = parse_formula("\\int_0^1 x\\,dx", :latex)
      mathml = parse_formula(
        '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
        "<msubsup><mo>&#x222b;</mo><mn>0</mn><mn>1</mn></msubsup>" \
        "<mi>x</mi><mo>&#x2145;</mo><mi>x</mi></math>", :mathml
      )
      expect(equivalent?(latex, mathml, :alpha)).to be(true)
    end

    it "renames lambda-bound variables" do
      left = parse_formula("\\lambda x. x", :latex)
      right = parse_formula("\\lambda y. y", :latex)
      other = parse_formula("\\lambda x. y", :latex)
      expect(equivalent?(left, right, :alpha)).to be(true)
      expect(equivalent?(left, other, :alpha)).to be(false)
    end

    it "renames the variable a limit binds over its body" do
      left = parse_formula("\\lim_{x \\to 0} f(x)", :latex)
      right = parse_formula("lim_(y -> 0) f(y)", :asciimath)
      other = parse_formula("lim_(y -> 0) f(x)", :asciimath)
      expect(equivalent?(left, right, :alpha)).to be(true)
      expect(equivalent?(left, other, :alpha)).to be(false)
    end

    it "normalizes notation spelling without algebra" do
      expect(equivalent?(parse_formula("\\frac{a}{b}", :latex),
                         parse_formula("a/b", :asciimath), :alpha))
        .to be(true)
      expect(equivalent?(parse_formula("2a", :asciimath),
                         parse_formula("2 \\cdot a", :latex), :alpha))
        .to be(true)
      expect(equivalent?(parse_formula("(a+b)", :asciimath),
                         parse_formula("a+b", :asciimath), :alpha))
        .to be(true)
      expect(equivalent?(parse_formula("\\sin(x)", :latex),
                         parse_formula("\\sin x", :latex), :alpha))
        .to be(true)
    end

    it "normalizes \\left...\\right fences" do
      left = parse_formula("\\left(a+b\\right)", :latex)
      plain = parse_formula("(a+b)", :asciimath)
      expect(equivalent?(left, plain, :alpha)).to be(true)
      expect(equivalent?(left, parse_formula("a+b", :asciimath), :alpha))
        .to be(true)
    end

    it "treats OMML letter runs as variables" do
      latex = parse_formula("a+b", :latex)
      omml = parse_formula(
        '<m:oMath xmlns:m="http://schemas.openxmlformats.org/' \
        'officeDocument/2006/math"><m:r><m:t>a</m:t></m:r>' \
        "<m:r><m:t>+</m:t></m:r><m:r><m:t>b</m:t></m:r></m:oMath>",
        :omml,
      )
      expect(equivalent?(latex, omml, :alpha)).to be(true)
    end

    it "binds the argument of a MathML function application" do
      latex = parse_formula("\\sin x", :latex)
      mathml = parse_formula(
        '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
        "<mi>sin</mi><mo>&#x2061;</mo><mi>x</mi></math>", :mathml
      )
      omml = parse_formula(
        '<m:oMath xmlns:m="http://schemas.openxmlformats.org/' \
        'officeDocument/2006/math"><m:r><m:t>sin</m:t></m:r>' \
        "<m:r><m:t>x</m:t></m:r></m:oMath>", :omml
      )
      expect(equivalent?(latex, mathml, :alpha)).to be(true)
      expect(equivalent?(latex, omml, :alpha)).to be(true)
    end

    it "compares OpenMath applications with other notations" do
      openmath = parse_formula(
        '<OMOBJ xmlns="http://www.openmath.org/OpenMath" version="2.0">' \
        '<OMA><OMS cd="arith1" name="plus"/><OMV name="b"/>' \
        "<OMV name=\"a\"/></OMA></OMOBJ>", :openmath
      )
      asciimath = parse_formula("b+a", :asciimath)
      expect(equivalent?(openmath, asciimath, :alpha)).to be(true)
      expect(equivalent?(openmath, asciimath, :ac)).to be(true)
    end
  end

  describe "ac profile" do
    it "canonicalizes associative and commutative addition" do
      expect(equivalent?(parse_formula("a+b+c", :asciimath),
                         parse_formula("c + a + b", :latex), :ac))
        .to be(true)
      expect(equivalent?(parse_formula("a+(b+c)", :asciimath),
                         parse_formula("(a+b)+c", :asciimath), :ac))
        .to be(true)
    end

    it "canonicalizes multiplication including juxtaposition" do
      expect(equivalent?(parse_formula("a*(b*c)", :asciimath),
                         parse_formula("c*b*a", :asciimath), :ac))
        .to be(true)
      expect(equivalent?(parse_formula("2a", :asciimath),
                         parse_formula("a * 2", :asciimath), :ac))
        .to be(true)
      expect(equivalent?(parse_formula("a \\cdot b", :latex),
                         parse_formula("b a", :asciimath), :ac))
        .to be(true)
    end

    it "canonicalizes set union and intersection with precedence" do
      expect(equivalent?(parse_formula("A \\cup B", :latex),
                         parse_formula("B ∪ A", :unicode), :ac))
        .to be(true)
      expect(equivalent?(
               parse_formula("A \\cap (B \\cap C)", :latex),
               parse_formula("(C \\cap B) \\cap A", :latex), :ac
             )).to be(true)
      expect(equivalent?(parse_formula("A \\cup B \\cap C", :latex),
                         parse_formula("B \\cap C \\cup A", :latex), :ac))
        .to be(true)
      expect(equivalent?(parse_formula("A \\cup B \\cap C", :latex),
                         parse_formula("(A \\cup B) \\cap C", :latex), :ac))
        .to be(false)
    end

    it "canonicalizes logical conjunction and disjunction" do
      expect(equivalent?(parse_formula("a \\land b", :latex),
                         parse_formula("b \\land a", :latex), :ac))
        .to be(true)
      expect(equivalent?(parse_formula("a \\lor (b \\lor c)", :latex),
                         parse_formula("c \\lor a \\lor b", :latex), :ac))
        .to be(true)
    end

    it "does not reorder subtraction" do
      expect(equivalent?(parse_formula("a-b", :asciimath),
                         parse_formula("b-a", :asciimath), :ac))
        .to be(false)
      expect(equivalent?(parse_formula("a-b-c", :asciimath),
                         parse_formula("c-b-a", :asciimath), :ac))
        .to be(false)
    end

    it "keeps times non-commutative by default" do
      left = parse_formula("a \\times b", :latex)
      right = parse_formula("b \\times a", :latex)
      expect(equivalent?(left, right, :ac)).to be(false)
      custom = Plurimath::Semantic::Profile.new(
        alpha_equivalence: true, associative_commutative: ["times"],
      )
      expect(described_class.equivalent?(left, right, profile: custom))
        .to be(true)
    end

    it "keeps cdot and times distinct" do
      dot = parse_formula("a \\cdot b", :latex)
      cross = parse_formula("a \\times b", :latex)
      expect(equivalent?(dot, cross, :ac)).to be(false)
    end

    it "supports commutative-only profiles without reassociation" do
      custom = Plurimath::Semantic::Profile.new(commutative: ["plus"])
      expect(described_class.equivalent?(
               parse_formula("a+b", :asciimath),
               parse_formula("b+a", :asciimath),
               profile: custom,
             )).to be(true)
      expect(described_class.equivalent?(
               parse_formula("a+b+c", :asciimath),
               parse_formula("c+a+b", :asciimath),
               profile: custom,
             )).to be(false)
    end

    it "matches the shared arithmetic precedence ladder" do
      expect(equivalent?(parse_formula("a+b*c", :asciimath),
                         parse_formula("c \\cdot b + a", :latex), :ac))
        .to be(true)
      expect(equivalent?(parse_formula("a+b*c", :asciimath),
                         parse_formula("(a+b)*c", :asciimath), :ac))
        .to be(false)
      expect(equivalent?(parse_formula("a^b^c", :latex),
                         parse_formula("(a^b)^c", :latex), :ac))
        .to be(true)
      expect(equivalent?(parse_formula("-a^2", :asciimath),
                         parse_formula("-(a^2)", :asciimath), :ac))
        .to be(true)
    end
  end

  describe "units profile" do
    it "normalizes derived units to the same dimension and scale" do
      expect(equivalent?(parse_formula("N", :unitsml),
                         parse_formula("kg*m*s^-2", :unitsml), :units))
        .to be(true)
      expect(equivalent?(parse_formula("J", :unitsml),
                         parse_formula("N*m", :unitsml), :units))
        .to be(true)
      expect(equivalent?(parse_formula("Hz", :unitsml),
                         parse_formula("s^-1", :unitsml), :units))
        .to be(true)
    end

    it "keeps differently scaled and affine units distinct" do
      expect(equivalent?(parse_formula("km", :unitsml),
                         parse_formula("m", :unitsml), :units))
        .to be(false)
      expect(equivalent?(parse_formula("degC", :unitsml),
                         parse_formula("K", :unitsml), :units))
        .to be(false)
    end

    it "does not normalize units without the units option" do
      expect(equivalent?(parse_formula("N", :unitsml),
                         parse_formula("kg*m*s^-2", :unitsml), :alpha))
        .to be(false)
      expect(equivalent?(parse_formula("N", :unitsml),
                         parse_formula("kg*m*s^-2", :unitsml), :ac))
        .to be(false)
    end

    it "normalizes units written in AsciiMath and as a quantity" do
      ascii = parse_formula('"unitsml(N)"', :asciimath)
      unitsml = parse_formula("kg*m*s^-2", :unitsml)
      expect(equivalent?(ascii, unitsml, :units)).to be(true)
      quantity_a = parse_formula('10 "unitsml(N)"', :asciimath)
      quantity_b = parse_formula('10 "unitsml(kg*m*s^-2)"', :asciimath)
      quantity_c = parse_formula('11 "unitsml(N)"', :asciimath)
      expect(equivalent?(quantity_a, quantity_b, :units)).to be(true)
      expect(equivalent?(quantity_a, quantity_c, :units)).to be(false)
    end

    it "keeps the canonical unit identity in the canonical form" do
      form = canonical(["N", :unitsml], :units)
      expect(form).to include("unit(")
      expect(form).to include("dimension_id=")
      expect(form).to eq(canonical(["kg*m*s^-2", :unitsml], :units))
      expect(canonical(["N", :unitsml], :structural))
        .to eq('row(unit("text:N"))')
    end
  end

  describe "declared equivalence boundaries" do
    it "does not simplify identity or zero elements" do
      expect(equivalent?(parse_formula("x+0", :asciimath),
                         parse_formula("x", :asciimath), :ac)).to be(false)
      expect(equivalent?(parse_formula("x*1", :asciimath),
                         parse_formula("x", :asciimath), :ac)).to be(false)
    end

    it "does not evaluate numeric expressions" do
      expect(equivalent?(parse_formula("2^3", :asciimath),
                         parse_formula("8", :asciimath), :ac)).to be(false)
      expect(equivalent?(parse_formula("2+3", :asciimath),
                         parse_formula("5", :asciimath), :ac)).to be(false)
    end

    it "does not distribute or factor" do
      expect(equivalent?(parse_formula("a*(b+c)", :asciimath),
                         parse_formula("a*b+a*c", :asciimath), :ac))
        .to be(false)
    end

    it "does not turn subtraction into negation or addition" do
      expect(equivalent?(parse_formula("a-b", :asciimath),
                         parse_formula("a+(-b)", :asciimath), :ac))
        .to be(false)
      expect(equivalent?(parse_formula("-a", :asciimath),
                         parse_formula("0-a", :asciimath), :ac))
        .to be(false)
    end

    it "does not cancel factors or divide out" do
      expect(equivalent?(parse_formula("a/a", :asciimath),
                         parse_formula("1", :asciimath), :ac)).to be(false)
    end
  end

  describe "#diff" do
    it "reports no differences for equivalent formulas" do
      result = diff(parse_formula("a+b", :asciimath),
                    parse_formula("b+a", :asciimath), :ac)
      expect(result.equivalent?).to be(true)
      expect(result.differences).to eq([])
      expect(result.to_s).to eq("equivalent (profile: ac)")
      expect(result.to_h["equivalent"]).to be(true)
    end

    it "reports a symbol difference with its path" do
      result = diff(parse_formula("a+b", :asciimath),
                    parse_formula("a+c", :asciimath), :ac)
      expect(result.equivalent?).to be(false)
      expect(result.differences.length).to eq(1)
      difference = result.differences.first
      expect(difference.kind).to eq(:value_mismatch)
      expect(difference.path).to eq(["args[1]"])
      expect(difference.message).to include('"b" vs "c"')
      expect(result.to_s).to include("not equivalent (profile: ac)")
      expect(result.to_s).to include("[args[1]] value_mismatch")
    end

    it "reports a head difference" do
      result = diff(parse_formula("a+b", :asciimath),
                    parse_formula("a*b", :asciimath), :alpha)
      expect(result.differences.map(&:kind)).to include(:head_mismatch)
      expect(result.differences.first.message)
        .to eq("head differs: plus vs cdot")
    end

    it "reports an arity difference for associative flattening" do
      result = diff(parse_formula("a+b+c", :asciimath),
                    parse_formula("a+b", :asciimath), :ac)
      kinds = result.differences.map(&:kind)
      expect(kinds).to include(:arity_mismatch)
      expect(result.differences.first.message)
        .to eq("arity differs: 3 vs 2")
    end

    it "reports a node kind difference" do
      result = diff(parse_formula("a+b", :asciimath),
                    parse_formula("a", :asciimath), :alpha)
      expect(result.differences.first.kind).to eq(:kind_mismatch)
      expect(result.differences.first.message)
        .to eq("node kind differs: call vs symbol")
    end

    it "reports a unit difference" do
      result = diff(parse_formula("N", :unitsml),
                    parse_formula("km", :unitsml), :units)
      expect(result.differences.first.kind).to eq(:unit_mismatch)
      expect(result.differences.first.message).to include("unit differs")
    end

    it "reports nested differences under role names" do
      left = parse_formula("\\frac{a+b}{c}", :latex)
      right = parse_formula("\\frac{a+d}{c}", :latex)
      result = diff(left, right, :alpha)
      difference = result.differences.first
      expect(difference.path).to eq(["numerator", "args[1]"])
      expect(difference.message).to include('"b" vs "d"')
    end

    it "reports ordered structural differences" do
      result = diff(parse_formula("a+b", :asciimath),
                    parse_formula("b+a", :asciimath), :structural)
      expect(result.differences.map(&:path))
        .to eq([["args[0]"], ["args[2]"]])
    end

    it "serializes to a plain hash" do
      result = diff(parse_formula("a+b", :asciimath),
                    parse_formula("a+c", :asciimath), :ac)
      hash = result.to_h
      expect(hash.keys).to eq(
        %w[profile equivalent left right differences],
      )
      expect(hash["left"]).to eq("plus(a, b)")
      expect(hash["differences"].first["path"]).to eq(["args[1]"])
      expect(hash["differences"].first["kind"]).to eq("value_mismatch")
    end
  end

  describe "canonical forms and terms" do
    it "returns the same canonical form for equivalent formulas" do
      left = parse_formula("a+b", :asciimath)
      right = parse_formula("b+a", :asciimath)
      repeated = Array.new(2) { canonical(left, :ac) }
      expect(canonical(left, :ac)).to eq("plus(a, b)")
      expect(canonical(right, :ac)).to eq("plus(a, b)")
      expect(repeated.uniq.length).to eq(1)
    end

    it "returns a structured term whose canonical text matches" do
      term = described_class.canonical_term(
        parse_formula("a+b", :asciimath), profile: :ac
      )
      expect(term).to be_a(Plurimath::Semantic::Term)
      expect(term.kind).to eq(:call)
      expect(term.name).to eq("plus")
      expect(term.args.map(&:canonical)).to eq(%w[a b])
      expect(term.canonical).to eq(canonical(["a+b", :asciimath], :ac))
      expect(term).to eq(described_class.canonical_term(
                           parse_formula("b+a", :asciimath), profile: :ac
                         ))
    end

    it "quotes non-identifier symbols and text in canonical text" do
      expect(described_class.canonical_form(
               parse_formula("a-b", :asciimath), profile: :alpha
             )).to eq("minus(a, b)")
      expect(described_class.canonical_form(
               parse_formula("|x|", :asciimath), profile: :alpha
             )).to include('sym("|")')
      expect(described_class.canonical_form(
               parse_formula("text(abc)", :asciimath), profile: :alpha
             )).to eq("text(\"abc\")")
    end

    it "falls back to a row term for a token list without one expression" do
      comma = Plurimath::Math::Formula.new(
        [Plurimath::Math::Symbols::Symbol.new("a"),
         Plurimath::Math::Symbols::Comma.new,
         Plurimath::Math::Symbols::Symbol.new("b")],
      )
      form = described_class.canonical_form(comma, profile: :alpha)
      expect(form).to eq('row(a, sym(","), b)')
      expect(described_class.equivalent?(comma, comma, profile: :alpha))
        .to be(true)
    end
  end

  describe "inputs" do
    it "accepts parsed formulas and [text, notation] pairs" do
      formula = parse_formula("a+b", :asciimath)
      pair = ["a+b", :asciimath]
      string_notation = ["a+b", "asciimath"]
      expect(equivalent?(formula, pair, :structural)).to be(true)
      expect(equivalent?(pair, string_notation, :structural)).to be(true)
    end

    it "wraps a bare model node in a formula" do
      node = Plurimath::Math::Number.new("2")
      formula = Plurimath::Math::Formula.new([Plurimath::Math::Number.new("2")])
      expect(equivalent?(node, formula, :structural)).to be(true)
    end

    it "refuses a bare string and malformed pairs" do
      expect { described_class.canonical_form("a+b") }
        .to raise_error(ArgumentError, /\[text, notation\] pair/)
      expect { described_class.canonical_form(["a+b"]) }
        .to raise_error(ArgumentError, /\[text, notation\] pair/)
      expect { described_class.canonical_form(nil) }
        .to raise_error(ArgumentError, /expected a Plurimath::Math::Formula/)
    end

    it "propagates a parse error from a notation pair" do
      expect { described_class.canonical_form(["\\frac{a", :latex]) }
        .to raise_error(Plurimath::Math::ParseError)
    end
  end

  describe "profiles" do
    it "resolves named profiles" do
      profile = Plurimath::Semantic::Profile.resolve(:ac)
      expect(profile.label).to eq("ac")
      expect(profile.alpha_equivalence?).to be(true)
      expect(profile.associative).to include("plus", "cdot", "union")
      expect(profile.commutative).to eq(profile.associative)
      expect(Plurimath::Semantic::Profile.resolve(profile)).to equal(profile)
      expect(Plurimath::Semantic::Profile.resolve("units").units?).to be(true)
      expect(Plurimath::Semantic::Profile.resolve(:structural).semantic?)
        .to be(false)
    end

    it "rejects an unknown profile" do
      expect { described_class.equivalent?("a", "a", profile: :bogus) }
        .to raise_error(ArgumentError, /unknown equivalence profile/)
    end

    it "normalizes operator aliases in configuration" do
      profile = Plurimath::Semantic::Profile.new(
        associative_commutative: ["+", :cdot, "∪", "times"],
      )
      expect(profile.associative)
        .to eq(%w[plus cdot union times])
      expect(profile.semantic?).to be(true)
    end

    it "rejects an unknown or non-binary operator" do
      expect do
        Plurimath::Semantic::Profile.new(associative_commutative: ["bogus"])
      end.to raise_error(ArgumentError, /unknown associative\/commutative/)
      expect do
        Plurimath::Semantic::Profile.new(commutative: ["eq"])
      end.to raise_error(ArgumentError, /unknown associative\/commutative/)
    end

    it "builds custom profiles with independent options" do
      profile = Plurimath::Semantic::Profile.new(
        alpha_equivalence: true, units: true,
      )
      expect(profile.alpha_equivalence?).to be(true)
      expect(profile.units?).to be(true)
      expect(profile.associative).to eq([])
      expect(profile.semantic?).to be(true)
      expect(profile.to_h).to include("units" => true,
                                      "alpha_equivalence" => true)
      expect(profile).to be_frozen
    end

    it "compares profiles by configuration" do
      named = Plurimath::Semantic::Profile.resolve(:alpha)
      custom = Plurimath::Semantic::Profile.new(alpha_equivalence: true)
      expect(named).to eq(custom)
      expect(named.hash).to eq(custom.hash)
      expect(named).not_to eq(Plurimath::Semantic::Profile.resolve(:ac))
    end
  end

  describe "equivalence relations" do
    it "is reflexive, symmetric and transitive under :ac" do
      formulas = [
        parse_formula("a+b", :asciimath),
        parse_formula("b + a", :latex),
        parse_formula("a+b", :unicode),
      ]
      formulas.each do |formula|
        expect(equivalent?(formula, formula, :ac)).to be(true)
      end
      formulas.combination(2).each do |left, right|
        expect(equivalent?(left, right, :ac))
          .to eq(equivalent?(right, left, :ac))
      end
      expect(equivalent?(formulas[0], formulas[1], :ac)).to be(true)
      expect(equivalent?(formulas[1], formulas[2], :ac)).to be(true)
      expect(equivalent?(formulas[0], formulas[2], :ac)).to be(true)
    end

    it "is transitive across unit normalizations" do
      n = parse_formula("N", :unitsml)
      derived = parse_formula("kg*m*s^-2", :unitsml)
      another = parse_formula("kg*m/(s^2)", :unitsml)
      expect(equivalent?(n, derived, :units)).to be(true)
      expect(equivalent?(n, another, :units)).to be(true)
      expect(equivalent?(derived, another, :units)).to be(true)
    end

    it "exposes module-level convenience functions" do
      left = ["a+b", :asciimath]
      right = ["b+a", :asciimath]
      expect(described_class.equivalent?(left, right, profile: :ac))
        .to be(true)
      expect(described_class.canonical_form(left, profile: :ac))
        .to eq("plus(a, b)")
      expect(described_class.diff(left, right, profile: :ac).equivalent?)
        .to be(true)
    end

    it "supports an Equivalence instance bound to a profile" do
      engine = Plurimath::Semantic::Equivalence.new(profile: :ac)
      expect(engine.profile).to eq(Plurimath::Semantic::Profile.resolve(:ac))
      expect(engine.equivalent?(["a+b", :asciimath],
                                ["b+a", :asciimath])).to be(true)
      expect(engine.canonical_form(["a+b", :asciimath]))
        .to eq("plus(a, b)")
      expect(engine.diff(["a+b", :asciimath],
                         ["a+c", :asciimath]).equivalent?).to be(false)
    end
  end
end
