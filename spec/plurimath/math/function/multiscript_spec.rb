require "spec_helper"

RSpec.describe Plurimath::Math::Function::Multiscript do
  describe ".to_omml" do
    # ECMA-376 CT_SPre is a sequence sPrePr?, sub, sup, e: the base is the
    # last argument, where the other script objects take it first.
    it "emits the arguments in CT_SPre schema order under the declared Math namespace" do
      multiscript = described_class.new(
        Plurimath::Math::Symbols::Symbol.new("2"),
        Plurimath::Math::Symbols::Symbol.new("3"),
        Plurimath::Math::Symbols::Symbol.new("1"),
      )
      omml = Plurimath::Math::Formula.new([multiscript]).to_omml

      namespace = Plurimath::Math::Formula::OMML_NAMESPACES[:"xmlns:m"]
      document = Moxml.new.parse(omml)
      spre = document.xpath("//m:sPre", "m" => namespace).first

      expect(spre).not_to be_nil
      expect(spre.namespace_uri).to eq(namespace)
      expect(spre.element_children.map(&:name)).to eq(%w[sub sup e])
      expect(spre.element_children.map(&:namespace_uri)).to all(eq(namespace))
    end
  end
end
