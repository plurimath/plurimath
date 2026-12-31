require "spec_helper"
require_relative "../../../support/shared_symbol_examples"

RSpec.describe Plurimath::Math::Symbols::Fint do
  describe ".initialize" do
    it "returns instance of Symbol Fint" do
      klass = described_class.new
      expect(klass).to be_a(described_class)
    end
  end

  it "maps \\fint to the finite-part integral U+2A0D" do
    expect(described_class.new.to_unicodemath).to eq("⨍")
    expect(described_class.new.to_omml_without_math_tag(true)).to eq("&#x2a0d;")
    expect(Plurimath::Math.parse("\\fint", :latex).to_mathml).to include("<mi>&#x2a0d;</mi>")
  end

  it_behaves_like "shared symbol renderings", "fint"
end
