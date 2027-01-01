# frozen_string_literal: true

require "spec_helper"

# MathML 4 makes mathvariant a global presentation attribute, so it may sit
# on an <mrow> (e.g. `<mrow mathvariant="script"><mi>R</mi><mi>N</mi></mrow>`).
# The mml V4 model keeps the attribute (plurimath/mml#98); Plurimath reads it
# as the font style it names and writes it back on the mrow.
RSpec.describe "mrow mathvariant" do
  def read(body)
    Plurimath::Math.parse(
      "<math xmlns='http://www.w3.org/1998/Math/MathML'>#{body}</math>",
      :mathml,
    )
  end

  let(:script_row) { "<mrow mathvariant='script'><mi>R</mi><mi>N</mi></mrow>" }

  it "wraps an mrow carrying mathvariant in the font style it names" do
    wrapped = read(script_row).value.first

    expect(wrapped).to be_a(Plurimath::Math::Function::FontStyle::Script)
    expect(wrapped.parameter_two).to eq("script")
  end

  it "keeps mathvariant on the mrow in MathML output" do
    expect(read(script_row).to_mathml).to include('mathvariant="script"')
  end

  it "converts the mrow mathvariant to LaTeX and AsciiMath font commands" do
    expect(read(script_row).to_latex).to include("\\mathcal{R N}")
    expect(read(script_row).to_asciimath).to include("mathcal(R N)")
  end
end
