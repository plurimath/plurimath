# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Mathml::Parser do
  def parse(xml)
    described_class.new(xml).parse
  end

  it "carries MathML's default comma separator when none is authored" do
    fenced = parse("<math><mfenced><mi>x</mi><mn>1</mn></mfenced></math>").value.first

    expect(fenced).to be_a(Plurimath::Math::Function::Fenced)
    expect(fenced.options).to eq(separators: ",")
  end

  it "keeps an authored empty separator as no separator and an authored list" do
    empty = parse('<math><mfenced separators=""><mi>x</mi><mn>1</mn></mfenced></math>').value.first
    list = parse('<math><mfenced separators=";"><mi>x</mi><mn>1</mn></mfenced></math>').value.first

    expect(empty.options).to eq(separators: "")
    expect(list.options).to eq(separators: ";")
  end
end
