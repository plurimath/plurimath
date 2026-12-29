# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Mathml::Parser do
  def parse(xml)
    described_class.new(xml).parse
  end

  let(:source) do
    <<~MATHML
      <math>
        <mstack stackalign="right">
          <msrow position="1"><mn>1</mn></msrow>
          <msline position="1" length="2"/>
          <msgroup position="2" shift="-1"><msrow position="1"><mn>3</mn></msrow></msgroup>
          <mscarries position="2" location="nw"><mn>4</mn></mscarries>
        </mstack>
      </math>
    MATHML
  end

  it "carries mstack geometry in options" do
    stack = parse(source).value.first
    rows = stack.parameter_one.value

    expect(stack).to be_a(Plurimath::Math::Function::Stackrel)
    expect(stack.options).to eq(stackalign: "right")
    expect(rows[0].options).to eq(position: 1)
    expect(rows[1]).to be_a(Plurimath::Math::Function::Msline)
    expect(rows[1].options).to eq(position: 1, length: 2)
    expect(rows[2]).to be_a(Plurimath::Math::Function::Msgroup)
    expect(rows[2].options).to eq(position: 2, shift: -1)
    expect(rows[2].parameter_one.first.options).to eq(position: 1)
    expect(rows[3]).to be_a(Plurimath::Math::Function::Scarries)
    expect(rows[3].options).to eq(position: 2, location: "nw")
  end

  it "writes the geometry attributes the notation can express" do
    mathml = parse(source).to_mathml

    expect(mathml).to include('<msline position="1" length="2"/>')
    expect(mathml).to include('<msgroup position="2" shift="-1">')
    expect(mathml).to include('<mscarries position="2" location="nw">')
  end

  it "keeps no options when the source authors no geometry" do
    stack = parse("<math><mstack><msrow><mn>1</mn></msrow></mstack></math>").value.first

    expect(stack.options).to be_nil
    expect(stack.parameter_one.options).to be_nil
  end
end
