# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Mathml::Parser do
  def parse(xml)
    described_class.new(xml).parse
  end

  it "carries mstyle mathbackground as a background Color" do
    formula = parse('<math><mstyle mathbackground="red"><mi>x</mi></mstyle></math>')
    color = formula.value.first

    expect(color).to be_a(Plurimath::Math::Function::Color)
    expect(color.options).to eq(backgroundcolor: true)
    expect(formula.to_mathml).to include('<mrow mathbackground="red">')
    expect(formula.to_latex).to eq('\\colorbox{"red"}{x}')
    expect(formula.to_unicodemath).to include("☁")
  end

  it "keeps mathcolor inside mathbackground" do
    formula = parse('<math><mstyle mathcolor="blue" mathbackground="red"><mi>x</mi></mstyle></math>')
    background = formula.value.first
    foreground = background.parameter_two

    expect(background.options).to eq(backgroundcolor: true)
    expect(foreground).to be_a(Plurimath::Math::Function::Color)
    expect(foreground.options).to be_nil
    expect(formula.to_mathml).to include('<mrow mathbackground="red">')
    expect(formula.to_mathml).to include('<mrow mathcolor="blue">')
  end
end
