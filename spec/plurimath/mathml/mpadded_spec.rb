# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Mathml::Parser do
  def parse(xml)
    described_class.new(xml).parse
  end

  it "keeps authored lspace, rspace and voffset of mpadded in options" do
    formula = parse('<math><mpadded lspace="0.2em" rspace="0.3em" voffset="0.4ex"><mi>y</mi></mpadded></math>')
    mpadded = formula.value.first

    expect(mpadded).to be_a(Plurimath::Math::Function::Mpadded)
    expect(mpadded.options).to eq(
      lspace: "0.2em", rspace: "0.3em", voffset: "0.4ex"
    )
    expect(formula.to_mathml).to include(
      '<mpadded lspace="0.2em" rspace="0.3em" voffset="0.4ex">'
    )
  end

  it "writes no OMML phantom zero-tag for a zero spacing option" do
    formula = parse('<math><mpadded lspace="0em"><mi>y</mi></mpadded></math>')
    omml = formula.to_omml

    expect(omml).not_to include("zeroAsc")
    expect(omml).not_to include("zeroDesc")
    expect(omml).not_to include("zeroWid")
  end

  it "still writes the OMML phantom zero-tag for a zero width" do
    formula = parse('<math><mpadded width="0em"><mi>y</mi></mpadded></math>')

    expect(formula.to_omml).to include("zeroWid")
  end
end
