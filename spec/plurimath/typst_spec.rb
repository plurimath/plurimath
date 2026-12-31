# frozen_string_literal: true

require "spec_helper"
require "plurimath/cli"

# The :typst notation (docs/typst.adoc, plurimath#855): reading Typst math
# into the Formula model, writing Formulas back as Typst math source, round
# trips, cross-notation conversions, errors and CLI registration.
RSpec.describe Plurimath::Typst do
  def parse(text)
    Plurimath::Math.parse(text, :typst)
  end

  def first(text)
    parse(text).value.first
  end

  def classes(text)
    parse(text).value.map { |node| node.class.name.split("::").last }
  end

  def typst_roundtrip(text)
    formula = parse(text)
    written = formula.to_typst
    reparsed = parse(written)
    expect(reparsed.to_typst).to eq(written)
    [formula, reparsed]
  end

  it "is a valid input and output type with a warm sample" do
    expect(Plurimath::Math::VALID_TYPES).to include(typst: described_class)
    expect(Plurimath::Math::INPUT_ONLY_TYPES).not_to include(:typst)
    expect(Plurimath::Math::WARM_SAMPLES).to have_key(:typst)
  end

  describe "input forms" do
    it "reads inline, block and bare equations with their display style" do
      expect(parse("$x$").displaystyle).to be(false)
      expect(parse("$ x $").displaystyle).to be(true)
      expect(parse("x").displaystyle).to be(true)
    end

    it "accepts surrounding whitespace around delimiters" do
      expect(parse("  $x + 1$  ").to_typst).to eq("x + 1")
      expect(parse("  $ x + 1 $  ").displaystyle).to be(true)
    end

    it "ignores #set and #show lines" do
      count = parse("#set math.frac(style: \"skewed\")\n$ a / b $")
      expect(count.value.first).to be_a(Plurimath::Math::Function::Frac)
      expect(parse("#show math.equation: set text(font: \"X\")\n$ x $").to_typst)
        .to eq("x")
    end

    it "ignores comments" do
      expect(parse("a + b // trailing\n + c").to_typst).to eq("a + b + c")
      expect(parse("a /* block /* nested */ end */ + b").to_typst).to eq("a + b")
    end
  end

  describe "identifiers, numbers and strings" do
    it "reads letters as variables and decimals as numbers" do
      formula = parse("x + 1.5")
      expect(formula.value.map(&:class)).to eq(
        [Plurimath::Math::Symbols::Symbol, Plurimath::Math::Symbols::Plus,
         Plurimath::Math::Number],
      )
      expect(formula.value.first.value).to eq("x")
      expect(formula.value.last.value).to eq("1.5")
    end

    it "resolves Typst symbol names through the symbol tables" do
      expect(first("alpha")).to be_a(Plurimath::Math::Symbols::Alpha)
      expect(first("oo")).to be_a(Plurimath::Math::Symbols::Oo)
      expect(first("NN")).to be_a(Plurimath::Math::Symbols::Nn)
      expect(first("arrow.r")).to be_a(Plurimath::Math::Symbols::Rightarrow)
      expect(first("integral.double")).to be_a(Plurimath::Math::Symbols::Iint)
    end

    it "reads Typst math shorthands" do
      expect(classes("a <= b != c -> d => e ... f")).to eq(
        %w[Symbol Le Symbol Ne Symbol Rightarrow Symbol UpcaseRightarrow Symbol Dots Symbol],
      )
    end

    it "reads symbol and function names written through their modules" do
      formula = parse("sym.alpha + math.frac(a, b)")
      expect(formula.value[0]).to be_a(Plurimath::Math::Symbols::Alpha)
      expect(formula.value[2]).to be_a(Plurimath::Math::Function::Frac)
    end

    it "reads quoted text strings with escapes" do
      expect(first('"hello world"')).to be_a(Plurimath::Math::Function::Text)
      expect(first('"a \\"quoted\\" word"').parameter_one).to eq('a "quoted" word')
      expect(first('""').parameter_one).to eq("")
    end

    it "refuses an unknown multi-letter identifier" do
      expect { parse("foo") }
        .to raise_error(Plurimath::Math::ParseError)
    end
  end

  describe "fractions and roots" do
    it "reads a/b as a fraction" do
      formula = first("a/b")
      expect(formula).to be_a(Plurimath::Math::Function::Frac)
      expect(formula.parameter_one.value).to eq("a")
      expect(formula.parameter_two.value).to eq("b")
    end

    it "absorbs a single layer of grouping parentheses in fraction operands" do
      numerator = first("(a + b)/c").parameter_one
      expect(numerator).to be_a(Plurimath::Math::Formula)
      expect(numerator.value.map { |v| v.class.name.split("::").last })
        .to eq(%w[Symbol Plus Symbol])

      fenced = first("((a + b))/c").parameter_one
      expect(fenced).to be_a(Plurimath::Math::Function::Fenced)
    end

    it "binds scripts tighter than the slash" do
      formula = first("a/b^2")
      expect(formula).to be_a(Plurimath::Math::Function::Frac)
      expect(formula.parameter_two).to be_a(Plurimath::Math::Function::Power)
    end

    it "is left associative for chained slashes" do
      formula = first("a/b/c")
      expect(formula).to be_a(Plurimath::Math::Function::Frac)
      expect(formula.parameter_one).to be_a(Plurimath::Math::Function::Frac)
      expect(formula.parameter_two.value).to eq("c")
    end

    it "reads sqrt, root(index, radicand) and the prefix root symbols" do
      expect(first("sqrt(x)")).to be_a(Plurimath::Math::Function::Sqrt)
      expect(first("sqrt(x)").parameter_one.value).to eq("x")

      root = first("root(3, x)")
      expect(root).to be_a(Plurimath::Math::Function::Root)
      expect(root.parameter_one.value).to eq("3")
      expect(root.parameter_two.value).to eq("x")

      expect(first("root(none, x)")).to be_a(Plurimath::Math::Function::Sqrt)
      expect(first("√x")).to be_a(Plurimath::Math::Function::Sqrt)
      expect(first("∛x").parameter_one.value).to eq("3")
      expect(first("∜x").parameter_one.value).to eq("4")
    end

    it "removes grouping parentheses from a prefix root operand" do
      radicand = first("√(a + b)").parameter_one
      expect(radicand).to be_a(Plurimath::Math::Formula)
      expect(radicand.value.length).to eq(3)
    end
  end

  describe "scripts and primes" do
    it "reads subscript, superscript and combined attachments" do
      expect(first("x_1")).to be_a(Plurimath::Math::Function::Base)
      expect(first("x^2")).to be_a(Plurimath::Math::Function::Power)
      %w[x_1^2 x^2_1].each do |source|
        node = first(source)
        expect(node).to be_a(Plurimath::Math::Function::PowerBase)
        expect(node.parameter_two.value).to eq("1")
        expect(node.parameter_three.value).to eq("2")
      end
    end

    it "strips grouping parentheses from a script operand" do
      exponent = first("x^(a + b)").parameter_two
      expect(exponent).to be_a(Plurimath::Math::Formula)
      expect(exponent.value.length).to eq(3)
    end

    it "is right associative for chained scripts" do
      formula = first("x^a^b")
      expect(formula).to be_a(Plurimath::Math::Function::Power)
      expect(formula.parameter_two).to be_a(Plurimath::Math::Function::Power)
    end

    it "attaches primes as a prime superscript" do
      expect(first("f'").parameter_two).to be_a(Plurimath::Math::Symbols::Prime)
      expect(first("g''").parameter_two).to be_a(Plurimath::Math::Symbols::Dprime)
      node = first("a'''_b")
      expect(node).to be_a(Plurimath::Math::Function::PowerBase)
      expect(node.parameter_two.value).to eq("b")
      expect(node.parameter_three).to be_a(Plurimath::Math::Symbols::Ppprime)
    end
  end

  describe "n-ary operators and limits" do
    it "reads sum with limits and the following operand" do
      node = first("sum_(i=1)^n i")
      expect(node).to be_a(Plurimath::Math::Function::Sum)
      expect(node.parameter_one).to be_a(Plurimath::Math::Formula)
      expect(node.parameter_one.value.map { |v| v.class.name.split("::").last })
        .to eq(%w[Symbol Equal Number])
      expect(node.parameter_two.value).to eq("n")
      expect(node.parameter_three.value).to eq("i")
    end

    it "reads product, integral and contour integral" do
      expect(first("product_(i=1)^n a_i")).to be_a(Plurimath::Math::Function::Prod)
      integral = first("integral_0^1 x dif x")
      expect(integral).to be_a(Plurimath::Math::Function::Int)
      expect(integral.parameter_one.value).to eq("0")
      expect(integral.parameter_two.value).to eq("1")
      expect(integral.parameter_three.value).to eq("x")
      expect(first("integral.cont_0^1 x")).to be_a(Plurimath::Math::Function::Oint)
      expect(first("integral.double_0^1 x")).to be_a(Plurimath::Math::Function::Nary)
    end

    it "leaves the operand nil when nothing follows the operator" do
      expect(first("sum_(i=1)^n").parameter_three).to be_nil
    end

    it "takes the next expression as the operand" do
      node = first("sum_(i=1)^n (a_i + b_i)")
      expect(node.parameter_three).to be_a(Plurimath::Math::Function::Fenced)
    end

    it "reads lim with its subscript and the following expression" do
      formula = parse("lim_(x -> 0) (sin x)/x")
      lim = formula.value.first
      expect(lim).to be_a(Plurimath::Math::Function::Lim)
      expect(lim.parameter_one.value.map { |v| v.class.name.split("::").last })
        .to eq(%w[Symbol Rightarrow Number])
      expect(formula.value.last).to be_a(Plurimath::Math::Function::Frac)
    end

    it "reads a log subscript" do
      formula = parse("log_2 x")
      expect(formula.value.first).to be_a(Plurimath::Math::Function::Log)
      expect(formula.value.first.parameter_one.value).to eq("2")
      expect(formula.value.last.value).to eq("x")
    end
  end

  describe "predefined operators" do
    it "binds a unary operator to the following expression" do
      node = first("sin x")
      expect(node).to be_a(Plurimath::Math::Function::Sin)
      expect(node.parameter_one.value).to eq("x")
    end

    it "keeps the parentheses of sin(x)" do
      node = first("sin(x)")
      expect(node).to be_a(Plurimath::Math::Function::Sin)
      expect(node.parameter_one).to be_a(Plurimath::Math::Function::Fenced)
    end

    it "attaches a superscript to the operator class" do
      formula = parse("sin^2 x")
      expect(formula.value[0]).to be_a(Plurimath::Math::Function::Power)
      expect(formula.value[0].parameter_one).to be_a(Plurimath::Math::Function::Sin)
      expect(formula.value[1].value).to eq("x")
    end

    it "reads operators without a Formula class as named symbols" do
      formula = parse("Pr A")
      expect(formula.value.first).to be_a(Plurimath::Math::Symbols::Symbol)
      expect(formula.value.first.value).to eq("Pr")
    end
  end

  describe "accents and attachments" do
    {
      "hat(x)" => Plurimath::Math::Function::Hat,
      "tilde(x)" => Plurimath::Math::Function::Tilde,
      "overline(x)" => Plurimath::Math::Function::Bar,
      "macron(x)" => Plurimath::Math::Function::Bar,
      "dot(x)" => Plurimath::Math::Function::Dot,
      "dot.double(x)" => Plurimath::Math::Function::Ddot,
      "diaer(x)" => Plurimath::Math::Function::Ddot,
      "arrow(x)" => Plurimath::Math::Function::Vec,
      "arrow.l.r(x)" => Plurimath::Math::Function::Overleftrightarrow,
    }.each do |source, klass|
      it "reads #{source} as #{klass.name.split('::').last}" do
        node = first(source)
        expect(node).to be_a(klass)
        expect(node.parameter_one.value).to eq("x")
      end
    end

    it "reads the accent short names without a dedicated class as Overset" do
      %w[arrow.l(x) grave(x) harpoon(x)].each do |source|
        node = first(source)
        expect(node).to be_a(Plurimath::Math::Function::Overset)
        expect(node.parameter_two.value).to eq("x")
      end
    end

    it "reads the generic accent function" do
      expect(first("accent(a, \\u{0303})")).to be_a(Plurimath::Math::Function::Tilde)
      expect(first("accent(a, arrow)")).to be_a(Plurimath::Math::Function::Vec)
    end

    it "reads attach with top, bottom and both" do
      expect(first("attach(a, t: b)")).to be_a(Plurimath::Math::Function::Overset)
      expect(first("attach(a, b: c)")).to be_a(Plurimath::Math::Function::Underset)
      both = first("attach(a, t: b, b: c)")
      expect(both).to be_a(Plurimath::Math::Function::Underover)
      expect(both.parameter_two.value).to eq("c")
      expect(both.parameter_three.value).to eq("b")
    end

    it "reads overbrace and underbrace with annotations" do
      over = first("overbrace(a + b, n)")
      expect(over).to be_a(Plurimath::Math::Function::Power)
      expect(over.parameter_one).to be_a(Plurimath::Math::Function::Obrace)
      expect(over.parameter_two.value).to eq("n")

      under = first("underbrace(c + d, m)")
      expect(under).to be_a(Plurimath::Math::Function::Base)
      expect(under.parameter_one).to be_a(Plurimath::Math::Function::Ubrace)
      expect(under.parameter_two.value).to eq("m")
    end
  end

  describe "delimiters" do
    it "reads matched delimiters as Fenced" do
      {
        "(a + b)" => [Plurimath::Math::Symbols::Paren::Lround,
                      Plurimath::Math::Symbols::Paren::Rround],
        "[x]" => [Plurimath::Math::Symbols::Paren::Lsquare,
                  Plurimath::Math::Symbols::Paren::Rsquare],
        "{x}" => [Plurimath::Math::Symbols::Paren::Lcurly,
                  Plurimath::Math::Symbols::Paren::Rcurly],
        "⟨x⟩" => [Plurimath::Math::Symbols::Paren::Langle,
                  Plurimath::Math::Symbols::Paren::Rangle],
      }.each do |source, (open_class, close_class)|
        node = first(source)
        expect(node).to be_a(Plurimath::Math::Function::Fenced)
        expect(node.parameter_one).to be_a(open_class)
        expect(node.parameter_three).to be_a(close_class)
      end
    end

    it "reads pipe bars as Vert symbols" do
      formula = parse("|x|")
      expect(formula.value.map { |v| v.class.name.split("::").last })
        .to eq(%w[Vert Symbol Vert])
    end

    it "reads the abs, norm, floor and ceil functions" do
      expect(first("abs(x)")).to be_a(Plurimath::Math::Function::Abs)
      expect(first("norm(x)")).to be_a(Plurimath::Math::Function::Norm)
      expect(first("floor(x)")).to be_a(Plurimath::Math::Function::Floor)
      expect(first("ceil(x)")).to be_a(Plurimath::Math::Function::Ceil)
    end

    it "reads lr as its delimited content" do
      inner = first("lr(]sum_(i=1)^n])")
      expect(inner).to be_a(Plurimath::Math::Formula)
      expect(inner.value.first).to be_a(Plurimath::Math::Symbols::Paren::Rsquare)
      expect(inner.value[1]).to be_a(Plurimath::Math::Function::Sum)
    end

    it "reads escaped braces as symbols" do
      formula = parse('\{x\}')
      expect(formula.value.first).to be_a(Plurimath::Math::Symbols::Paren::Lcurly)
      expect(formula.value.last).to be_a(Plurimath::Math::Symbols::Paren::Rcurly)
    end
  end

  describe "matrices, vectors, cases and binomials" do
    it "reads mat with Typst's default parentheses" do
      table = first("mat(1, 2; 3, 4)")
      expect(table).to be_a(Plurimath::Math::Function::Table::Pmatrix)
      expect(table.value.length).to eq(2)
      expect(table.value.map { |row| row.parameter_one.length }).to eq([2, 2])
      expect(table.value[0].parameter_one[0].parameter_one.first.value).to eq("1")
    end

    it "reads mat delimiters from the delim argument" do
      expect(first('mat(delim: "[", 1, 2; 3, 4)'))
        .to be_a(Plurimath::Math::Function::Table::Bmatrix)
      expect(first("mat(delim: #none, 1, 2; 3, 4)"))
        .to be_a(Plurimath::Math::Function::Table::Matrix)
      custom = first('mat(delim: #("⟨", "⟩"), 1, 2; 3, 4)')
      expect(custom).to be_a(Plurimath::Math::Function::Table)
      expect(custom.open_paren).to be_a(Plurimath::Math::Symbols::Paren::Langle)
    end

    it "reads vec as a one-column table" do
      table = first("vec(1, 2, 3)")
      expect(table).to be_a(Plurimath::Math::Function::Table::Pmatrix)
      expect(table.value.length).to eq(3)
      expect(table.value.map { |row| row.parameter_one.length }).to eq([1, 1, 1])
    end

    it "reads cases branches with & alignment cells" do
      table = first('cases(1 & "if" x > 0, 0 & "otherwise")')
      expect(table).to be_a(Plurimath::Math::Function::Table::Cases)
      expect(table.value.length).to eq(2)
      expect(table.value.map { |row| row.parameter_one.length }).to eq([2, 2])
      expect(table.value[1].parameter_one[1].parameter_one.first)
        .to be_a(Plurimath::Math::Function::Text)
    end

    it "reads binom as a two-row table" do
      table = first("binom(n, k)")
      expect(table).to be_a(Plurimath::Math::Function::Table)
      expect(table.value.length).to eq(2)
      expect(table.value[0].parameter_one.first.parameter_one.first.value).to eq("n")
      expect(table.value[1].parameter_one.first.parameter_one.first.value).to eq("k")
      typst_xml = Plurimath::Math::Formula.new([table]).to_mathml
      expect(typst_xml).to eq(Plurimath::Math.parse('\binom{n}{k}', :latex).to_mathml)
    end

    it "reads mat with a single row of comma-separated cells" do
      table = first("mat(1, 2, 3)")
      expect(table.value.length).to eq(1)
      expect(table.value.first.parameter_one.length).to eq(3)
    end
  end

  describe "fonts and layout wrappers" do
    {
      "bb(R)" => Plurimath::Math::Function::FontStyle::DoubleStruck,
      "bold(x)" => Plurimath::Math::Function::FontStyle::Bold,
      "italic(x)" => Plurimath::Math::Function::FontStyle::Italic,
      "upright(d)" => Plurimath::Math::Function::FontStyle::Normal,
      "serif(r)" => Plurimath::Math::Function::FontStyle::Normal,
      "sans(A)" => Plurimath::Math::Function::FontStyle::SansSerif,
      "frak(g)" => Plurimath::Math::Function::FontStyle::Fraktur,
      "mono(z)" => Plurimath::Math::Function::FontStyle::Monospace,
      "cal(L)" => Plurimath::Math::Function::FontStyle::Script,
      "scr(S)" => Plurimath::Math::Function::FontStyle::Script,
    }.each do |source, klass|
      it "reads #{source} as #{klass.name.split('::').last}" do
        expect(first(source)).to be_a(klass)
      end
    end

    it "returns the body of layout wrappers and ignores their parameters" do
      expect(parse("display(x) + inline(y) + script(z) + sscript(w)").to_typst)
        .to eq("x + y + z + w")
      expect(parse('class("relation", x)').to_typst).to eq("x")
      expect(parse("stretch(->, size: #150%)").to_typst).to eq("->")
      expect(parse("scripts(sum)_1^2").to_typst).to eq("sum_1^2")
    end

    it "reads op as text" do
      formula = parse('op("custom", limits: #true)_(n -> oo) n')
      expect(formula.value.first).to be_a(Plurimath::Math::Function::Base)
      expect(formula.value.first.parameter_one)
        .to be_a(Plurimath::Math::Function::Text)
    end

    it "reads cancel and underline" do
      expect(first("cancel(x)")).to be_a(Plurimath::Math::Function::Cancel)
      expect(first("underline(y)")).to be_a(Plurimath::Math::Function::Ul)
    end
  end

  describe "writing" do
    {
      "x^2 + 1/2" => "x^2 + 1/2",
      "(a + b)/c" => "(a + b)/c",
      "a/b/c" => "a/b/c",
      "sqrt(x) + root(3, y)" => "sqrt(x) + root(3, y)",
      "x_1^2" => "x_1^2",
      "f'(x)" => "f' (x)",
      "sum_(i=1)^n i" => "sum_(i = 1)^n i",
      "integral_0^1 x dif x" => "integral_0^1 x d x",
      "lim_(x -> 0) (sin x)/x" => "lim_(x -> 0) (sin x)/x",
      "hat(x) + tilde(y) + overline(a b)" => "hat(x) + tilde(y) + overline(a b)",
      "attach(a, t: b, b: c)" => "attach(a, b: c, t: b)",
      "overbrace(a + b, n)" => "overbrace(a + b, n)",
      "mat(1, 2; 3, 4)" => "mat(1, 2; 3, 4)",
      'mat(delim: "[", 1, 2; 3, 4)' => 'mat(delim: "[", 1, 2; 3, 4)',
      "mat(delim: #none, 1, 2; 3, 4)" => "mat(delim: #none, 1, 2; 3, 4)",
      'cases(1 & "if" x > 0, 0 & "otherwise")' =>
        'cases(1 & "if" x > 0, 0 & "otherwise")',
      "binom(n, k)" => "binom(n, k)",
      "bb(R) + bold(x) + upright(d)" => "bb(R) + bold(x) + upright(d)",
      '"hello world" + x' => '"hello world" + x',
      "a <= b != c -> d => e" => "a <= b != c -> d => e",
      "alpha + beta = oo" => "alpha + beta = oo",
      "a \\ b" => "a \\ b",
    }.each do |source, expected|
      it "writes #{source} as #{expected} and reparses to the same source" do
        formula, _reparsed = typst_roundtrip(source)
        expect(formula.to_typst).to eq(expected)
      end
    end

    it "writes a visible round fence with a second layer as a fraction operand" do
      formula = Plurimath::Math.parse('\frac{(a)}{b}', :latex)
      expect(formula.to_typst).to eq("((a))/b")
      expect(parse(formula.to_typst).to_typst).to eq("((a))/b")
    end

    it "writes a compound script base and exponent with parentheses" do
      expect(parse("(a + b)^2").to_typst).to eq("(a + b)^2")
      expect(Plurimath::Math.parse('\frac{a}{b}^{2}', :latex).to_typst)
        .to eq("(a/b)^2")
    end

    it "writes unsupported Formula nodes with UnsupportedError" do
      phantom = Plurimath::Math.parse('\phantom{x}', :latex)
      expect { phantom.to_typst }
        .to raise_error(Plurimath::Typst::UnsupportedError)
    end
  end

  describe "cross-notation conversion" do
    it "converts a Typst formula to LaTeX and MathML" do
      formula = parse("sum_(i=1)^n i")
      expect(formula.to_latex).to eq("\\sum_{i = 1}^{n} i")
      expect(formula.to_mathml).to include("<munderover>").and include("<mo>&#x2211;</mo>")
    end

    it "converts a LaTeX formula to Typst" do
      formula = Plurimath::Math.parse('\frac{a+b}{c} + \sqrt{x}', :latex)
      expect(formula.to_typst).to eq("(a + b)/c + sqrt(x)")
      expect(parse(formula.to_typst).to_typst).to eq(formula.to_typst)
    end

    it "converts a MathML formula to Typst" do
      xml = '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
            "<mfrac><mi>a</mi><mi>b</mi></mfrac></math>"
      formula = Plurimath::Math.parse(xml, :mathml)
      expect(formula.to_typst).to eq("a/b")
      expect(parse(formula.to_typst).to_typst).to eq("a/b")
    end

    it "writes the same Typst source for equivalent Typst and LaTeX input" do
      pairs = {
        "(a + b)/c" => '\frac{a+b}{c}',
        "sqrt(x)" => '\sqrt{x}',
        "x_1^2" => "x_1^2",
        "sum_(i=1)^n i" => '\sum_{i=1}^n i',
        "hat(x) + tilde(y) + dot(u) + dot.double(w) + arrow(v)" =>
          '\hat{x} + \tilde{y} + \dot{u} + \ddot{w} + \vec{v}',
        "sin x" => '\sin x',
        "lim_(x -> 0) (sin x)/x" => '\lim_{x \to 0} \frac{\sin x}{x}',
        "alpha + beta = oo" => '\alpha + \beta = \infty',
        "mat(1, 2; 3, 4)" =>
          "\\begin{pmatrix} 1 & 2 \\\\ 3 & 4 \\end{pmatrix}",
        'mat(delim: "[", 1, 2; 3, 4)' =>
          "\\begin{bmatrix} 1 & 2 \\\\ 3 & 4 \\end{bmatrix}",
        "binom(n, k)" => '\binom{n}{k}',
      }
      pairs.each do |typst_source, latex_source|
        typst_formula = parse(typst_source)
        latex_formula = Plurimath::Math.parse(latex_source, :latex)
        expect(latex_formula.to_typst).to eq(typst_formula.to_typst)
      end
    end

    it "writes the same MathML for equivalent Typst and MathML input" do
      typst = parse("(a + b)/c")
      mathml = Plurimath::Math.parse(
        '<math xmlns="http://www.w3.org/1998/Math/MathML"><mfrac>' \
        "<mrow><mi>a</mi><mo>+</mo><mi>b</mi></mrow><mi>c</mi></mfrac></math>",
        :mathml,
      )
      expect(typst.to_mathml).to eq(mathml.to_mathml)
    end
  end

  describe "errors" do
    def refusal(text)
      parse(text)
      raise "expected #{text.inspect} to be refused"
    rescue Plurimath::Math::ParseError => e
      e
    end

    {
      "" => "empty",
      "   " => "empty",
      "$ x" => "unterminated-equation",
      "$x$ + $y$" => "multiple-equations",
      "foo" => "unknown-identifier",
      "frac" => "missing-arguments",
      "frac(a)" => "wrong-arity",
      "mat(1, 2" => "unclosed-delimiter",
      "a/" => "unexpected-token",
      '"abc' => "unterminated-string",
      "a /* x" => "unterminated-comment",
      "x + #y" => "unsupported-code",
      "attach(a, tl: b)" => "unsupported-attachment",
      "underbracket(x)" => "unsupported-function",
    }.each do |source, category|
      it "refuses #{source.inspect} as #{category}" do
        error = refusal(source)
        expect(error.category).to eq(category)
        expect(error.cause).to be_a(Plurimath::Typst::ParseError)
        expect(error.cause.category).to eq(category)
      end
    end

    it "reports offsets into the original input" do
      error = refusal("x + #y")
      expect(error.byte_offset).to eq(4)
      expect(error.char_offset).to eq(4)

      error = refusal("$ x + foo $")
      expect(error.byte_offset).to eq(6)
      expect(error.char_offset).to eq(6)
    end

    it "refuses the malformed escapes and comments Typst refuses" do
      expect { parse('"\\q"') }
        .to raise_error(Plurimath::Math::ParseError)
      expect { parse("\\u{110000}") }
        .to raise_error(Plurimath::Math::ParseError)
      expect { parse("a $ b") }
        .to raise_error(Plurimath::Math::ParseError)
    end
  end

  describe "CLI" do
    it "converts Typst input to another notation" do
      expect do
        Plurimath::Cli.start(["convert", "-i", "x^2 + 1/2", "-f", "typst", "-t", "latex"])
      end.to output(/x\^\{2\} \+ \\frac\{1\}\{2\}/).to_stdout
    end

    it "converts another notation to Typst output" do
      expect do
        Plurimath::Cli.start(["convert", "-i", "sqrt(x)", "-f", "asciimath", "-t", "typst"])
      end.to output("sqrt(x)\n").to_stdout
    end
  end
end
