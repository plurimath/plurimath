# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Math::Function::Mod do
  def parse(text, type = :asciimath)
    Plurimath::Math.parse(text, type)
  end

  it "writes the remainder concept for mod" do
    mathml = parse("a mod b").to_mathml(intent: true)

    expect(mathml).to include('intent="remainder(a,b)"')
  end

  it "names a complex operand with an arg reference" do
    mathml = parse("(a + b) mod c").to_mathml(intent: true)

    expect(mathml).to include('intent="remainder($a1,c)"')
    expect(mathml).to include('arg="a1"')
  end

  it "leaves mod without intent when the option is off" do
    mathml = parse("a mod b").to_mathml

    expect(mathml).not_to include("intent=")
    expect(mathml).not_to include("arg=")
  end

  it "does not write an intent for a mod without both operands" do
    mod = described_class.new(
      nil,
      Plurimath::Math::Symbols::Symbol.new("b"),
    )
    mathml = Plurimath::Math::Formula.new([mod]).to_mathml(intent: true)

    expect(mathml).not_to include("remainder(")
  end
end
