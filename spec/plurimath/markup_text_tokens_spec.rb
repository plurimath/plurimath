require "spec_helper"

# An identifier or a text that the markup readers keep as entity references is
# written with its characters in the two text notations (plurimath#683).
RSpec.describe Plurimath::Math do
  let(:omml_run) do
    '<m:oMath xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math" ' \
      'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">' \
      "<m:r><m:t>#{text}</m:t></m:r></m:oMath>"
  end
  let(:text) { "д" }

  {
    "a MathML identifier" => [:mathml, "<math><mi>д</mi></math>", "д", "д"],
    "a MathML accented identifier" => [:mathml, "<math><mi>é</mi></math>", "é", "é"],
    "a MathML multi-character identifier" => [:mathml, "<math><mi>°C</mi></math>", "°C", "°C"],
    "a MathML text" => [:mathml, "<math><mtext>°</mtext></math>", "\\text{°}", "\"°\""],
    "an OMML identifier run" => [:omml, nil, "д", "д"],
    "an HTML identifier" => [:html, "<i>д</i>", "д", "д"],
  }.each do |label, (type, source, latex, asciimath)|
    it "writes #{label} with its characters" do
      formula = described_class.parse(source || omml_run, type)

      expect(formula.to_latex).to eq(latex)
      expect(formula.to_asciimath).to eq(asciimath)
    end
  end

  it "writes an OMML text run with its characters" do
    source = omml_run.sub("<m:t>д</m:t>", "<m:t>°C</m:t>")
    formula = described_class.parse(source, :omml)

    expect(formula.to_latex).to eq("\\text{°C}")
    expect(formula.to_asciimath).to eq("\"°C\"")
  end

  it "writes a unit's symbol with its characters, from AsciiMath input" do
    formula = described_class.parse('25.00 "unitsml(degC)"', :asciimath)

    expect(formula.to_latex).to eq("25.00 \\mathrm{°C}")
    expect(formula.to_asciimath).to eq("25.00 rm(°C)")
  end

  it "reads the written LaTeX back to the same formula" do
    formula = described_class.parse("<math><mi>д</mi></math>", :mathml)
    again = described_class.parse(formula.to_latex, :latex)

    expect(again.to_mathml).to eq(formula.to_mathml)
  end
end
