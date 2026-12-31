# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::PresentationProfile do
  let(:profile) { :iso_80000_2 }

  def parse(input)
    Plurimath::Math.parse(input, :asciimath)
  end

  def identifiers(xml)
    Moxml.new.parse(xml).xpath("//*[local-name()='mi']").map do |token|
      [token.text, token["mathvariant"]]
    end
  end

  def runs(xml)
    ns = { "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math" }
    Moxml.new.parse(xml).xpath("//m:r", ns).map do |run|
      [run.at_xpath("./m:t", ns)&.text,
       run.at_xpath("./m:rPr/m:sty", ns)&.[]("m:val")]
    end
  end

  %w[pi π e].each do |input|
    it "renders #{input} explicitly upright in MathML and OMML (#129)" do
      formula = parse(input)
      name = input == "pi" ? "π" : input
      expect(identifiers(formula.to_mathml(profile: profile))).to eq([[name, "normal"]])
      expect(runs(formula.to_omml(profile: profile))).to eq([[name, "p"]])
    end
  end

  it "renders the imaginary unit upright and lets context select a running index" do
    formula = parse("i")
    expect(identifiers(formula.to_mathml(profile: profile))).to eq([["i", "normal"]])
    expect(runs(formula.to_omml(profile: profile))).to eq([["i", "p"]])
    expect(identifiers(formula.to_mathml(profile: profile, context: { i: :variable })))
      .to eq([["i", "italic"]])
    expect(runs(formula.to_omml(profile: profile, context: { i: :variable })))
      .to eq([["i", "i"]])
  end

  { "forall x in A" => "∀", "exists x in A" => "∃" }.each do |input, quantifier|
    it "renders the #{quantifier} quantifier upright in MathML and OMML" do
      formula = parse(input)
      expect(identifiers(formula.to_mathml(profile: profile))).to include([quantifier, "normal"])
      expect(runs(formula.to_omml(profile: profile))).to include([quantifier, "p"])
      expect(identifiers(formula.to_mathml)).to include([quantifier, nil])
    end
  end

  it "inserts a thin space between a function name and its argument" do
    formula = parse("sin x")
    output = formula.to_mathml(profile: profile)
    expect(output).to match(
      %r{<mi>sin</mi>\s*<mo lspace="0" rspace="0">&#x2009;</mo>\s*<mi mathvariant="italic">x</mi>},
    )
    expect(output).not_to eq(formula.to_mathml)
    expect(formula.to_mathml).not_to include("&#x2009;")
    expect(formula.to_omml(profile: profile)).to include("<m:t>&#x2009;</m:t>")
    expect(parse("log x").to_mathml(profile: profile)).to include("&#x2009;")
  end

  it "separates binary operators with thin spaces but not unary signs" do
    binary = Moxml.new.parse(parse("a+b").to_mathml(profile: profile))
    operator = binary.xpath("//*[local-name()='mo']").find { |node| node.text == "+" }
    expect([operator["lspace"], operator["rspace"]]).to eq(%w[0.1667em 0.1667em])

    unary = Moxml.new.parse(parse("-a").to_mathml(profile: profile))
    minus = unary.xpath("//*[local-name()='mo']").first
    expect(minus.text).to eq("−")
    expect([minus["lspace"], minus["rspace"]]).to eq([nil, nil])

    signed = Moxml.new.parse(parse("a=-b").to_mathml(profile: profile))
    operators = signed.xpath("//*[local-name()='mo']")
    expect(operators[0]["lspace"]).to eq("0.1667em")
    expect([operators[1]["lspace"], operators[1]["rspace"]]).to eq([nil, nil])
  end

  it "keeps single-letter subscripts italic while multi-letter and numeric subscripts stay upright" do
    expect(identifiers(parse("x_i").to_mathml(profile: profile))).to eq(
      [["x", "italic"], ["i", "italic"]],
    )
    expect(identifiers(parse("x_1").to_mathml(profile: profile))).to eq([["x", "italic"]])
    expect(Moxml.new.parse(parse("x_1").to_mathml(profile: profile))
      .xpath("//*[local-name()='mn']").map(&:text)).to eq(["1"])
    expect(parse("x_max").to_mathml(profile: profile)).to include("<mi>max</mi>")
  end

  it "supports upright dimension symbols through context declarations" do
    output = parse("dim v = L T^-1").to_mathml(
      profile: profile, context: { L: :constant, T: :constant },
    )
    expect(output).to include("&#x2009;")
    expect(identifiers(output)).to include(["L", "normal"], ["T", "normal"])
  end

  ["Pi(n,varphi,k)", "F(x)", "P(x)", "K(x)", "E(x)", "I(x)"].each do |input|
    it "treats #{input} as a context-free function (#142)" do
      formula = parse(input)
      name = input.start_with?("Pi") ? "Π" : input[0]
      expect(identifiers(formula.to_mathml(profile: profile)).first).to eq([name, "normal"])
      expect(runs(formula.to_omml(profile: profile)).first).to eq([name, "p"])
      expect(identifiers(formula.to_mathml(profile: profile)).drop(1).map(&:last)).to all(eq("italic"))
    end
  end

  it "declares the ISO 80000-2 context-free function list" do
    expect(described_class::ISO_80000_2_CONTEXT_FREE_FUNCTIONS)
      .to include("sin", "exp", "ln", "arcsin", "sinh", "arsinh", "Re", "erf",
                  "erfc", "Γ", "F", "E", "Π", "K", "P", "J", "Ai", "Bi")

    gamma = Plurimath::Math.parse("\\Gamma(x)", :latex)
    expect(identifiers(gamma.to_mathml(profile: profile)).first).to eq(["Γ", "normal"])

    erf = Plurimath::Math.parse("\\operatorname{erf}(x)", :latex)
    expect(identifiers(erf.to_mathml(profile: profile)).first).to eq(["erf", "normal"])

    expect(identifiers(parse("P(x)").to_mathml(profile: profile)).first).to eq(["P", "normal"])
    expect(identifiers(parse("G(x)").to_mathml(profile: profile)).first).to eq(["G", "italic"])
  end

  it "encodes a role on one occurrence with explicit source font markup" do
    formula = Plurimath::Math.parse("\\mathit{e} + e", :latex)
    xml = formula.to_mathml(profile: profile)
    expect(xml).to include('<mrow mathvariant="italic">')
    expect(xml).to include('<mi mathvariant="normal">e</mi>')
    expect(runs(formula.to_omml(profile: profile))).to include(["e", "i"], ["e", "p"])
  end

  it "puts bare single-letter identifiers on the italic variable fallback" do
    formula = parse("Pi+F+G+H+f(x)")
    expect(identifiers(formula.to_mathml(profile: profile)).map(&:last)).to all(eq("italic"))
    expect(runs(formula.to_omml(profile: profile)).filter_map(&:last)).to all(eq("i"))
  end

  it "does not infer a function from square brackets" do
    expect(identifiers(parse("F[x]").to_mathml(profile: profile)).first).to eq(["F", "italic"])
  end

  it "uses explicit variables ahead of profile assumptions" do
    formula = parse("e+pi+F(x)")
    context = { "e" => :variable, "pi" => :variable, "F" => :variable }
    expect(identifiers(formula.to_mathml(profile: profile, context: context))).to eq(
      [["e", "italic"], ["π", "italic"], ["F", "italic"], ["x", "italic"]],
    )
    expect(runs(formula.to_omml(profile: profile, context: context))).to include(
      ["e", "i"], ["π", "i"], ["F", "i"],
    )
  end

  it "accepts explicit constant and context-free function declarations" do
    formula = parse("a+f(x)")
    context = { a: :constant, f: :context_free_function }
    expect(identifiers(formula.to_mathml(profile: profile, context: context))).to eq(
      [["a", "normal"], ["f", "normal"], ["x", "italic"]],
    )
    expect(runs(formula.to_omml(profile: profile, context: context))).to include(
      ["a", "p"], ["f", "p"],
    )
  end

  it "preserves explicit MathML variants ahead of semantic context" do
    formula = Plurimath::Math.parse(
      '<math xmlns="http://www.w3.org/1998/Math/MathML"><mi mathvariant="italic">π</mi></math>',
      :mathml,
    )
    context = { pi: :constant }
    expect(formula.to_mathml(profile: profile, context: context)).to eq(formula.to_mathml)
    expect(formula.to_omml(profile: profile, context: context)).to eq(formula.to_omml)
    expect(runs(formula.to_omml(profile: profile, context: context))).to eq([["π", "i"]])
  end

  it "preserves an explicit font around a whole expression" do
    formula = parse("bb(e+pi)")
    expect(formula.to_mathml(profile: profile)).to eq(formula.to_mathml)
    expect(formula.to_omml(profile: profile)).to eq(formula.to_omml)
  end

  it "projects nested argument sequences" do
    formula = parse("sqrt(Pi(n,varphi,k)+F(e))")
    expect(identifiers(formula.to_mathml(profile: profile))).to include(
      ["Π", "normal"], ["F", "normal"], ["e", "normal"], ["n", "italic"],
    )
    expect(runs(formula.to_omml(profile: profile))).to include(["Π", "p"], ["F", "p"], ["e", "p"])
  end

  it "allows profiles to declare different constants and function names" do
    custom = described_class.new(constants: ["a"], context_free_functions: ["f"])
    formula = parse("a+e+f(x)+F(x)")
    expect(identifiers(formula.to_mathml(profile: custom))).to eq(
      [["a", "normal"], ["e", nil], ["f", "normal"], ["x", nil], ["F", nil], ["x", nil]],
    )
  end

  it "does not change the stored model or later default output" do
    formula = parse("pi+e+Pi(n,varphi,k)")
    model = formula.to_json
    defaults = [formula.to_mathml, formula.to_omml]
    formula.to_mathml(profile: profile)
    formula.to_omml(profile: profile, context: { e: :variable })
    expect(formula.to_json).to eq(model)
    expect([formula.to_mathml, formula.to_omml]).to eq(defaults)
    expect(identifiers(defaults.first).map(&:last)).to all(be_nil)
    expect(runs(defaults.last).map(&:last)).to all(be_nil)
  end

  it "keeps inline display and split-line profile rendering" do
    formula = Plurimath::Math::Formula.new([
      Plurimath::Math::Symbols::Pi.new,
      Plurimath::Math::Function::Linebreak.new,
      Plurimath::Math::Symbols::Symbol.new("e"),
    ])
    xml = formula.to_mathml(profile: profile, display_style: false, split_on_linebreak: true)
    expect(xml.scan('displaystyle="false"').length).to eq(2)
    expect(xml.scan('mathvariant="normal"').length).to eq(2)
    expect(runs(formula.to_omml(profile: profile, split_on_linebreak: true))).to include(
      ["π", "p"], ["e", "p"],
    )
  end

  it "keeps number formatting independent of identifier semantics" do
    formatter = Plurimath::Formatter::Standard.new(locale: "de")
    formula = parse("1234.5+e")
    default = Moxml.new.parse(formula.to_mathml(formatter: formatter))
    selected = Moxml.new.parse(formula.to_mathml(formatter: formatter, profile: profile))
    expect(selected.xpath("//*[local-name()='mn']").map(&:text)).to eq(
      default.xpath("//*[local-name()='mn']").map(&:text),
    )
    expect(identifiers(selected.to_xml)).to include(["e", "normal"])
  end

  it "rejects an unknown profile" do
    expect { parse("e").to_mathml(profile: :unknown) }.to raise_error(ArgumentError, /Unknown presentation profile/)
  end

  it "requires a selected profile for semantic context" do
    expect { parse("e").to_omml(context: { e: :constant }) }.to raise_error(ArgumentError, /requires a presentation profile/)
  end

  it "rejects unknown or conflicting semantic roles" do
    expect { parse("e").to_mathml(profile: profile, context: { e: :unknown }) }.to raise_error(ArgumentError, /Unknown identifier role/)
    expect do
      parse("pi").to_mathml(profile: profile, context: { pi: :constant, "π" => :variable })
    end.to raise_error(ArgumentError, /Conflicting roles/)
  end
end
