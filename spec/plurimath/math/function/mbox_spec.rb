require "spec_helper"

RSpec.describe Plurimath::Math::Function::Mbox do
  describe ".to_omml" do
    # ECMA-376 has no bare m:t: the boxed text is a run wherever it is written.
    it "writes the text as a run" do
      omml = Plurimath::Math.parse("\\mbox{hi}", :latex).to_omml

      expect(omml).to include("<m:t>hi</m:t>")
      expect(Moxml.new.parse(omml).xpath("//m:oMath/*", "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math").map(&:name))
        .to eq(["r"])
    end

    # A font style builds the run around the text itself, so a bold boxed
    # text keeps its style.
    it "keeps a font style applied to the boxed text" do
      omml = Plurimath::Math.parse("\\mathbf{\\mbox{x}}", :latex).to_omml

      expect(omml).to include('<m:sty m:val="b"/>')
    end
  end
end
