# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Mathml::Parser, "#parse" do
  let(:mathml) do
    '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
      "<mfrac><mi>a</mi><mi>b</mi></mfrac></math>"
  end

  it "translates a MathML string" do
    expect(described_class.new(mathml).parse.to_mathml).to include("<mfrac>")
  end

  it "translates the Mml model the parser builds" do
    model = Mml::V4.parse(mathml)

    expect(described_class.new(model).parse).to eq(described_class.new(mathml).parse)
  end

  it "translates a host's Mml::V3::Math model" do
    model = Mml::V3.parse(mathml)
    expect(model).to be_a(Mml::V3::Math)

    expect(described_class.new(model).parse).to eq(described_class.new(mathml).parse)
  end

  it "does not serialize the model to XML" do
    model = Mml::V4.parse(mathml)
    allow(model).to receive(:to_xml)

    described_class.new(model).parse

    expect(model).not_to have_received(:to_xml)
  end

  it "reaches the model through Plurimath::Mathml" do
    model = Mml::V4.parse(mathml)

    expect(Plurimath::Mathml.new(model).to_formula)
      .to eq(described_class.new(mathml).parse)
  end

  it "refuses a value that is neither a MathML string nor an Mml math model" do
    expect { described_class.new(42).parse }
      .to raise_error(ArgumentError, /MathML string or an Mml::Math model/)
  end
end
