# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Mathml::Parser do
  def parse(xml)
    described_class.new(xml).parse
  end

  it "wraps an mn in the font style its mathvariant names" do
    formula = parse('<math><mn mathvariant="bold">123</mn></math>')
    number = formula.value.first

    expect(number).to be_a(Plurimath::Math::Function::FontStyle::Bold)
    expect(number.parameter_one).to be_a(Plurimath::Math::Number)
    expect(number.parameter_one.value).to eq("123")
    expect(formula.to_mathml).to include('<mrow mathvariant="bold">')
    expect(formula.to_latex).to eq("\\mathbf{123}")
    expect(formula.to_asciimath).to eq("mathbf(123)")
    expect(formula.to_omml).to include('<m:sty m:val="b"/>')
  end

  it "wraps an mtext in the font style its mathvariant names" do
    formula = parse('<math><mtext mathvariant="bold-fraktur">A</mtext></math>')
    text = formula.value.first

    expect(text).to be_a(Plurimath::Math::Function::FontStyle::BoldFraktur)
    expect(text.parameter_one).to be_a(Plurimath::Math::Function::Text)
    expect(text.parameter_one.value).to eq("A")
    expect(formula.to_mathml).to include('<mrow mathvariant="bold-fraktur">')
    expect(formula.to_omml).to include('<m:scr m:val="fraktur"/>')
    expect(formula.to_omml).to include('<m:sty m:val="b"/>')
  end

  it "wraps an ms in the font style its mathvariant names" do
    formula = parse('<math><ms mathvariant="italic">abc</ms></math>')
    literal = formula.value.first

    expect(literal).to be_a(Plurimath::Math::Function::FontStyle::Italic)
    expect(literal.parameter_one).to be_a(Plurimath::Math::Function::Ms)
    expect(literal.parameter_one.parameter_one).to eq("abc")
    expect(formula.to_mathml).to include('<mrow mathvariant="italic">')
    expect(formula.to_latex).to eq("\\mathit{\\text{“abc”}}")
    expect(formula.to_asciimath).to eq('ii("“abc”")')
    expect(formula.to_omml).to include('<m:sty m:val="i"/>')
  end

  it "leaves each token unwrapped without a known mathvariant" do
    expect(parse("<math><mn>123</mn></math>").value.first).to be_a(Plurimath::Math::Number)
    expect(parse("<math><mtext>A</mtext></math>").value.first).to be_a(Plurimath::Math::Function::Text)
    expect(parse("<math><ms>abc</ms></math>").value.first).to be_a(Plurimath::Math::Function::Ms)
    expect(parse('<math><mn mathvariant="unknown">123</mn></math>').value.first)
      .to be_a(Plurimath::Math::Number)
    expect(parse('<math><mtext mathvariant="unknown">A</mtext></math>').value.first)
      .to be_a(Plurimath::Math::Function::Text)
    expect(parse('<math><ms mathvariant="unknown">abc</ms></math>').value.first)
      .to be_a(Plurimath::Math::Function::Ms)
  end
end
