# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Latex::Parser do
  describe "an escaped curly brace as a delimiter" do
    subject(:formula) { Plurimath::Math.parse("\\{a\\}", :latex) }

    it "reads as one Fenced on the curly paren classes" do
      fenced = formula.value.first
      expect(formula.value.size).to eq(1)
      expect(fenced).to be_a(Plurimath::Math::Function::Fenced)
      expect(fenced.parameter_one).to be_a(Plurimath::Math::Symbols::Paren::Lcurly)
      expect(fenced.parameter_three).to be_a(Plurimath::Math::Symbols::Paren::Rcurly)
    end

    it "writes the brace, never the LaTeX escape, in every other format" do
      expect(formula.to_latex).to eq("\\{ a \\}")
      expect(formula.to_asciimath).to eq("{a}")
      expect(formula.to_unicodemath).to eq("{a}")
      expect(formula.to_html).to eq("<i>{</i>a<i>}</i>")
      expect(formula.to_mathml).to include("<mo>{</mo>").and include("<mo>}</mo>")
      omml = formula.to_omml
      expect(omml).to include('<m:begChr m:val="{"/>').and include('<m:endChr m:val="}"/>')
    end

    it "round-trips through LaTeX" do
      expect(Plurimath::Math.parse(formula.to_latex, :latex).to_latex).to eq("\\{ a \\}")
    end
  end
end
