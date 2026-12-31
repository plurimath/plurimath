# frozen_string_literal: true

require "spec_helper"

# MathML 4 `intent` and `arg` preservation (plurimath#853): any element
# carrying them keeps them on the model and writes them back.
RSpec.describe Plurimath::Mathml do
  def read(xml)
    Plurimath::Math.parse(xml, :mathml)
  end

  def wrap(body)
    <<~MATHML
      <math xmlns="http://www.w3.org/1998/Math/MathML">#{body}</math>
    MATHML
  end

  def intent_node(formula)
    formula.value.first
  end

  describe "an element carrying intent and arg" do
    let(:input) do
      wrap(<<~MATHML)
        <mrow intent=":function($f, $x)">
          <mi arg="f">y</mi>
          <mi arg="x">x</mi>
        </mrow>
      MATHML
    end

    it "keeps the intent value verbatim" do
      node = intent_node(read(input))

      expect(node).to be_a(Plurimath::Math::Function::Intent)
      expect(node.parameter_two.parameter_one).to eq(":function($f, $x)")
    end

    it "keeps the arg annotations of the referenced children" do
      node = intent_node(read(input))
      args = node.parameter_one.value.map do |child|
        expect(child).to be_a(Plurimath::Math::Function::Arg)
        child.parameter_two.value
      end

      expect(args).to eq(%w[f x])
    end

    it "writes the intent and the arg attributes back" do
      output = read(input).to_mathml

      expect(output).to include('intent=":function($f, $x)"')
      expect(output).to include('<mi arg="f">y</mi>')
      expect(output).to include('<mi arg="x">x</mi>')
    end

    it "reads its own output back to the same model" do
      formula = read(input)

      expect(read(formula.to_mathml).value).to eq(formula.value)
    end
  end

  it "keeps intent on a token element" do
    formula = read(wrap('<mi arg="v" intent=":variable">x</mi>'))
    node = intent_node(formula)

    expect(node).to be_a(Plurimath::Math::Function::Intent)
    expect(node.parameter_one).to be_a(Plurimath::Math::Function::Arg)
    expect(node.parameter_one.parameter_two.value).to eq("v")

    output = formula.to_mathml
    expect(output).to include('arg="v"')
    expect(output).to include('intent=":variable"')
    expect(read(output).value).to eq(formula.value)
  end

  it "keeps intent on a structured element" do
    formula = read(wrap(<<~MATHML))
      <msup intent="power($base,$exp)">
        <mi arg="base">x</mi>
        <mi arg="exp">n</mi>
      </msup>
    MATHML

    output = formula.to_mathml
    expect(output).to include('intent="power($base,$exp)"')
    expect(output).to include('<mi arg="base">x</mi>')
    expect(output).to include('<mi arg="exp">n</mi>')
    expect(read(output).value).to eq(formula.value)
  end

  it "keeps intent on a single-child mrow" do
    formula = read(wrap('<mrow intent="foo($x)"><mi arg="x">x</mi></mrow>'))
    node = intent_node(formula)

    expect(node).to be_a(Plurimath::Math::Function::Intent)
    expect(node.parameter_two.parameter_one).to eq("foo($x)")

    output = formula.to_mathml
    expect(output).to include('intent="foo($x)"')
    expect(output).to include('arg="x"')
    expect(read(output).value).to eq(formula.value)
  end

  it "keeps intent on the math root as the formula content" do
    formula = read(<<~MATHML)
      <math xmlns="http://www.w3.org/1998/Math/MathML" intent="math-wide">
        <mi>x</mi>
        <mo>+</mo>
        <mn>1</mn>
      </math>
    MATHML

    expect(formula).to be_a(Plurimath::Math::Formula)
    node = intent_node(formula)
    expect(node).to be_a(Plurimath::Math::Function::Intent)
    expect(node.parameter_two.parameter_one).to eq("math-wide")
    expect(formula.to_mathml).to include('intent="math-wide"')
  end

  it "keeps a nested intent without overwriting the inner one" do
    formula = read(wrap(<<~MATHML))
      <mrow intent="outer($x)">
        <mi arg="x" intent="inner">x</mi>
        <mo>+</mo>
        <mn>1</mn>
      </mrow>
    MATHML

    output = formula.to_mathml
    expect(output).to include('intent="outer($x)"')
    expect(output).to include('intent="inner"')
    expect(read(output).value).to eq(formula.value)
  end

  it "keeps a nested arg without overwriting the inner one" do
    formula = read(wrap(<<~MATHML))
      <mrow arg="outer">
        <mi arg="inner">x</mi>
      </mrow>
    MATHML

    output = formula.to_mathml
    expect(output).to include('arg="outer"')
    expect(output).to include('arg="inner"')
    expect(read(output).value).to eq(formula.value)
  end

  {
    "a custom concept with a property and arg references" => "custom-concept:prefix ($a, $b)",
    "a self-property list" => ":pause-medium",
    "literals, a number and a reference" => "wibble(_x, 2.5, $a)",
    "an unknown property" => "weird:unknown-concept",
    "several properties" => "f:prefix:suffix($x)",
  }.each do |description, intent|
    it "keeps #{description} verbatim" do
      formula = read(wrap(<<~MATHML))
        <mrow intent="#{intent}"><mi arg="a">x</mi></mrow>
      MATHML
      output = formula.to_mathml

      expect(intent_node(formula).parameter_two.parameter_one).to eq(intent)
      expect(output).to include(%(intent="#{intent}"))
      expect(read(output).value).to eq(formula.value)
    end
  end

  it "keeps a read intent instead of synthesising one when writing with intent: true" do
    formula = read(wrap(<<~MATHML))
      <mrow intent="absolute-value(x)">
        <mo>|</mo>
        <mi>x</mi>
        <mo>|</mo>
      </mrow>
    MATHML

    output = formula.to_mathml(intent: true)

    expect(output.scan(/intent="([^"]*)"/).flatten).to eq(["absolute-value(x)"])
    expect(read(output).value).to eq(formula.value)
  end

  describe "elements without intent" do
    it "writes no intent or arg attribute" do
      output = read(wrap("<mi>x</mi><mo>+</mo><mn>1</mn>")).to_mathml

      expect(output).not_to include("intent=")
      expect(output).not_to include("arg=")
    end
  end

  describe "the uncertainty marker" do
    it "stays an Uncertainty node rather than an Intent" do
      formula = read(wrap(<<~MATHML))
        <mrow intent="standard-uncertainty(1.230,0.004)">
          <mn>1.230</mn>
          <mrow><mo>(</mo><mn>0.004</mn><mo>)</mo></mrow>
        </mrow>
      MATHML

      expect(intent_node(formula))
        .to be_a(Plurimath::Math::Function::Uncertainty)
      expect(formula.to_mathml)
        .to include('intent="standard-uncertainty(1.230,0.004)"')
    end
  end

  describe "other notation writers" do
    it "omits arg annotations without changing the expression" do
      plain = read(wrap("<mi>x</mi><mo>+</mo><mn>1</mn>"))
      annotated = read(
        wrap('<mi arg="lhs">x</mi><mo>+</mo><mn arg="rhs">1</mn>'),
      )

      %i[to_asciimath to_latex to_omml to_html].each do |writer|
        expect(annotated.public_send(writer))
          .to eq(plain.public_send(writer))
      end
    end

    it "omits the intent string from OMML and HTML" do
      formula = read(wrap(<<~MATHML))
        <mrow intent="custom-intent-string">
          <mi>x</mi>
          <mo>+</mo>
          <mn>1</mn>
        </mrow>
      MATHML

      expect(formula.to_omml).not_to include("custom-intent-string")
      expect(formula.to_html).not_to include("custom-intent-string")
    end
  end
end
