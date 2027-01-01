# frozen_string_literal: true

require "spec_helper"

RSpec.describe "MathML Core compatibility" do
  def parse_mathml(xml)
    Plurimath::Math.parse(xml, :mathml)
  end

  it "normalises legacy mfenced to a Core-safe mrow of mo delimiters" do
    formula = parse_mathml(
      '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
      '<mfenced open="[" close="]"><mi>a</mi><mi>b</mi></mfenced></math>',
    )
    xml = formula.to_mathml

    expect(xml).not_to include("mfenced")
    expect(xml).to include("<mo>[</mo>")
    expect(xml).to include("<mo>]</mo>")
    expect(xml).to include("<mi>a</mi>")
    expect(xml).to include("<mi>b</mi>")
  end

  it "keeps token-level mathvariant on mi" do
    formula = parse_mathml(
      '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
      '<mi mathvariant="normal">e</mi></math>',
    )
    expect(formula.to_mathml).to include('mathvariant="normal"')
  end

  it "preserves mrow mathvariant even though MathML Core does not render it" do
    formula = parse_mathml(
      '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
      '<mrow mathvariant="bold"><mi>x</mi></mrow></math>',
    )
    expect(formula.to_mathml).to include('mathvariant="bold"')
  end

  it "preserves legacy menclose notation as the non-Core fallback" do
    formula = parse_mathml(
      '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
      '<menclose notation="box"><mi>x</mi></menclose></math>',
    )
    xml = formula.to_mathml
    expect(xml).to include('<menclose notation="box">')
    expect(xml).to include("<mi>x</mi>")
  end
end
