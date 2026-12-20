require "spec_helper"

RSpec.describe Plurimath::Math::Function::Ms do
  describe ".to_omml" do
    # ECMA-376 has no bare m:t: the string literal is a plain run.
    it "writes the literal as a run" do
      mathml = '<math xmlns="http://www.w3.org/1998/Math/MathML"><ms>A</ms></math>'
      omml = Plurimath::Mathml::Parser.new(mathml).parse.to_omml
      runs = Moxml.new.parse(omml).xpath("//m:oMath/*", "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math")

      expect(runs.map(&:name)).to eq(["r"])
      expect(omml).to include("<m:t>“A”</m:t>")
    end
  end
end
