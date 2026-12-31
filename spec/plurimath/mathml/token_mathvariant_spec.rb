# frozen_string_literal: true

require "spec_helper"

# MathML 3 gives mathvariant to every token element: mn, mtext and ms wrap
# their token in the FontStyle class the way mi and mo do.
RSpec.describe Plurimath::Mathml::Parser do
  describe "token mathvariant" do
    def read(body)
      Plurimath::Math.parse(
        "<math xmlns='http://www.w3.org/1998/Math/MathML'>#{body}</math>",
        :mathml,
      )
    end

    it "wraps mtext in its mathvariant font style" do
      token = read("<mtext mathvariant='bold-fraktur'>A</mtext>").value.first

      expect(token).to be_a(Plurimath::Math::Function::FontStyle::BoldFraktur)
      expect(token.parameter_one).to be_a(Plurimath::Math::Function::Text)
      expect(token.parameter_one.value).to eq("A")
      expect(token.parameter_two).to eq("bold-fraktur")
    end

    it "wraps mn in its mathvariant font style" do
      token = read("<mn mathvariant='bold'>1</mn>").value.first

      expect(token).to be_a(Plurimath::Math::Function::FontStyle::Bold)
      expect(token.parameter_one).to be_a(Plurimath::Math::Number)
      expect(token.parameter_one.value).to eq("1")
      expect(token.parameter_two).to eq("bold")
    end

    it "wraps ms in its mathvariant font style, keeping its quotes" do
      token = read("<ms mathvariant='italic' lquote='[' rquote=']'>x</ms>").value.first

      expect(token).to be_a(Plurimath::Math::Function::FontStyle::Italic)
      expect(token.parameter_one).to eq(
        Plurimath::Math::Function::Ms.new("x", { lquote: "[", rquote: "]" }),
      )
      expect(token.parameter_two).to eq("italic")
    end

    it "spells the variant back in the MathML writer" do
      expect(read("<mtext mathvariant='bold'>A</mtext>").to_mathml)
        .to include('mathvariant="bold"')
    end

    it "leaves tokens without mathvariant unwrapped" do
      expect(read("<mtext>A</mtext>").value.first)
        .to be_a(Plurimath::Math::Function::Text)
      expect(read("<mn>1</mn>").value.first).to be_a(Plurimath::Math::Number)
      expect(read("<ms>x</ms>").value.first)
        .to be_a(Plurimath::Math::Function::Ms)
    end
  end
end
