# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Omml::Translator do
  let(:namespace) { "http://schemas.openxmlformats.org/officeDocument/2006/math" }

  def omath(xml)
    %(<m:oMathPara xmlns:m="#{namespace}"><m:oMath>#{xml}</m:oMath></m:oMathPara>)
  end

  def phantom(content, show: "off")
    properties = show ? %(<m:phantPr><m:show m:val="#{show}"/></m:phantPr>) : ""
    "<m:phant>#{properties}<m:e>#{content}</m:e></m:phant>"
  end

  def run_node(text)
    "<m:r><m:t>#{text}</m:t></m:r>"
  end

  it "reads a hidden phantom as a Phantom node around its argument" do
    formula = Plurimath::Math.parse(omath(phantom(run_node("x"))), :omml)

    expect(formula.value.length).to eq(1)
    expect(formula.value.first).to be_a(Plurimath::Math::Function::Phantom)
    expect(formula.value.first.parameter_one)
      .to be_a(Plurimath::Math::Function::Text)
    expect(formula.value.first.parameter_one.parameter_one).to eq("x")
  end

  it "reads a hidden phantom written from a MathML mphantom back to the same formula" do
    formula = Plurimath::Math.parse(
      '<math xmlns="http://www.w3.org/1998/Math/MathML"><mphantom><mn>2</mn></mphantom></math>',
      :mathml,
    )

    expect(formula.value.first).to be_a(Plurimath::Math::Function::Phantom)
    expect(Plurimath::Math.parse(formula.to_omml, :omml)).to eq(formula)
  end

  it "writes a hidden phantom back as the m:phant it was read from" do
    xml = omath(phantom(run_node("2")))
    formula = Plurimath::Math.parse(xml, :omml)

    expect(formula.to_omml).to include(
      "<m:phant>", '<m:show m:val="off"/>', "<m:e>"
    )
    expect(Plurimath::Math.parse(formula.to_omml, :omml)).to eq(formula)
  end

  it "keeps a visible phantom's content as ordinary nodes" do
    shown = Plurimath::Math.parse(omath(phantom(run_node("x"), show: "on")), :omml)
    defaulted = Plurimath::Math.parse(
      omath("<m:phant><m:e>#{run_node('x')}</m:e></m:phant>"), :omml
    )

    expect(shown.value.map(&:class))
      .not_to include(Plurimath::Math::Function::Phantom)
    expect(defaulted.value.map(&:class))
      .not_to include(Plurimath::Math::Function::Phantom)
  end

  it "still reads an uncertainty marker phantom inside m:box as the uncertainty" do
    original = Plurimath::Math.parse('"ustd(1.230, 0.004)"', :asciimath)

    expect(Plurimath::Math.parse(original.to_omml, :omml)).to eq(original)
  end
end
