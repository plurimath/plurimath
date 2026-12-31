# frozen_string_literal: true

require "spec_helper"

# An <annotation-xml> has no `value`; a semantics entry reads its mixed
# content as text (plurimath#807), never an object address.
RSpec.describe Plurimath::Mathml::Parser do
  def read(body)
    Plurimath::Math.parse(
      "<math xmlns='http://www.w3.org/1998/Math/MathML'>#{body}</math>",
      :mathml,
    )
  end

  def annotation_values(formula)
    formula.value.first.parameter_two
  end

  it "records an annotation-xml entry as its content text" do
    formula = read(
      "<semantics><mi>x</mi>" \
      "<annotation-xml encoding='MathML-Content'><ci>x</ci></annotation-xml>" \
      "<annotation encoding='application/x-tex'>x</annotation></semantics>",
    )
    entries = annotation_values(formula)

    expect(entries.map(&:keys)).to eq([[:annotation], [:"annotation-xml"]])
    expect(entries[0][:annotation].map(&:value)).to eq(["x"])
    expect(entries[1][:"annotation-xml"].map(&:value)).to eq(["x"])
  end

  it "reads nested element text and skips whitespace-only text" do
    input = [
      "<semantics><mi>y</mi><annotation-xml encoding='MathML-Presentation'>\n",
      "  <mrow>\n",
      "    <mi>a</mi>\n",
      "    <mo>+</mo>\n",
      "    <mn>1</mn>\n",
      "  </mrow>\n",
      "</annotation-xml></semantics>",
    ].join
    formula = read(input)
    entry = annotation_values(formula).first

    expect(entry[:"annotation-xml"].map(&:value)).to eq(["a+1"])
  end

  it "reads mixed text and element content in document order" do
    formula = read(
      "<semantics><mi>y</mi><annotation-xml>a<ci>x</ci>b</annotation-xml></semantics>",
    )
    entry = annotation_values(formula).first

    expect(entry[:"annotation-xml"].map(&:value)).to eq(["axb"])
  end

  it "reads an empty annotation-xml as empty text" do
    formula = read("<semantics><mi>y</mi><annotation-xml/></semantics>")
    entry = annotation_values(formula).first

    expect(entry[:"annotation-xml"].map(&:value)).to eq([""])
  end

  it "writes annotation-xml content without an object address" do
    formula = read(
      "<semantics><mi>x</mi>" \
      "<annotation-xml encoding='MathML-Content'><ci>x</ci></annotation-xml></semantics>",
    )
    mathml = formula.to_mathml

    expect(mathml).not_to include("#<")
    expect(mathml).to include('<annotation-xml encoding="MathML-Content">')
    expect(mathml).to include("<ci>x</ci>")
  end
end
