# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Mathml::Parser do
  def parse(xml)
    described_class.new(xml).parse
  end

  it "keeps a plain mspace with its authored extents" do
    mspace = parse('<math><mspace width="50px" height="20px" depth="5px"/></math>').value.first

    expect(mspace).to be_a(Plurimath::Math::Function::Mspace)
    expect(mspace.width).to eq("50px")
    expect(mspace.height).to eq("20px")
    expect(mspace.depth).to eq("5px")
  end

  it "leaves absent extents nil and wraps a mathbackground panel" do
    bare = parse('<math><mspace width="1em"/></math>').value.first
    expect(bare.width).to eq("1em")
    expect(bare.height).to be_nil
    expect(bare.depth).to be_nil

    panel = parse('<math><mspace width="50px" mathbackground="red"/></math>').value.first
    expect(panel).to be_a(Plurimath::Math::Function::Color)
    expect(panel.options).to eq(backgroundcolor: true)
    expect(panel.parameter_one).to be_a(Plurimath::Math::Function::Text)
    expect(panel.parameter_one.parameter_one).to eq("red")
    expect(panel.parameter_two).to be_a(Plurimath::Math::Function::Mspace)
  end

  it "keeps the linebreak node of a breaking mspace and spells mspace back" do
    br = parse('<math><mspace linebreak="newline"/></math>').value.first
    expect(br).to be_a(Plurimath::Math::Function::Linebreak)

    formula = parse('<math><mspace width="50px" height="20px"/></math>')
    mathml = formula.to_mathml
    expect(mathml).to include("<mspace")
    expect(mathml).to include('width="50px"')
    expect(mathml).to include('height="20px"')
    expect(formula.to_latex).to include("\\hspace{50px}")
    expect(parse('<math><mspace height="3ex"/></math>').to_latex).not_to include("hspace")
  end
end
