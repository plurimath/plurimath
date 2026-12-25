# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Xml do
  describe ".expand_entities" do
    it "escapes a bare ampersand and keeps every reference" do
      expect(described_class.expand_entities("<a>,  & z &amp; w &#x26; &#38; &nbsp; &</a>"))
        .to eq("<a>,  &amp; z &amp; w &#x26; &#38; &#xa0; &amp;</a>")
    end

    it "keeps an unknown named entity for the parser to refuse" do
      expect(described_class.expand_entities("<a>&foo;</a>")).to eq("<a>&foo;</a>")
    end
  end

  describe "a bare ampersand in markup text" do
    it "survives an OMML parse as text" do
      omml = '<m:oMathPara xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math">' \
             "<m:oMath><m:r><m:t>,  &</m:t></m:r></m:oMath></m:oMathPara>"

      expect(Plurimath::Math.parse(omml, :omml).to_asciimath).to eq(",  &")
    end

    it "parses a bare ampersand the same as its escaped form" do
      bare = '<math xmlns="http://www.w3.org/1998/Math/MathML"><mtext>a & b</mtext></math>'
      escaped = '<math xmlns="http://www.w3.org/1998/Math/MathML"><mtext>a &amp; b</mtext></math>'

      expect(Plurimath::Math.parse(bare, :mathml).to_mathml)
        .to eq(Plurimath::Math.parse(escaped, :mathml).to_mathml)
    end
  end
end
