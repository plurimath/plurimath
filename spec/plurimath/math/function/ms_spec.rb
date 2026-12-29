require "spec_helper"

RSpec.describe Plurimath::Math::Function::Ms do
  def parse(xml)
    Plurimath::Mathml::Parser.new(xml).parse
  end

  describe ".to_omml" do
    # ECMA-376 has no bare m:t: the literal is a plain run.
    it "writes the literal as a run" do
      mathml = '<math xmlns="http://www.w3.org/1998/Math/MathML"><ms>A</ms></math>'
      omml = Plurimath::Mathml::Parser.new(mathml).parse.to_omml
      runs = Moxml.new.parse(omml).xpath("//m:oMath/*", "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math")

      expect(runs.map(&:name)).to eq(["r"])
      expect(omml).to include("<m:t>“A”</m:t>")
    end
  end

  describe "authored MathML quotes" do
    it "carries lquote and rquote in options and writes them back" do
      formula = parse(%q{<math><ms lquote="'" rquote="'">x</ms></math>})
      ms = formula.value.first

      expect(ms.options).to eq(lquote: "'", rquote: "'")
      expect(ms.to_latex(options: {})).to eq("\\text{'x'}")
      expect(ms.to_asciimath).to eq(%q{"'x'"})
      expect(formula.to_mathml).to include(%q{<ms lquote="'" rquote="'">x</ms>})
    end

    it "keeps the spellings' curly quotes when none are authored" do
      ms = parse("<math><ms>x</ms></math>").value.first

      expect(ms.options).to be_nil
      expect(ms.to_latex(options: {})).to eq("\\text{“x”}")
    end

    it "spells an authored empty quote as no quote character" do
      ms = parse('<math><ms lquote="">x</ms></math>').value.first

      expect(ms.to_latex(options: {})).to eq("\\text{x”}")
    end
  end
end
