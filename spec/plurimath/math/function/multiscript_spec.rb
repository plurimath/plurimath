require "spec_helper"

RSpec.describe Plurimath::Math::Function::Multiscript do
  describe ".to_omml" do
    # ECMA-376 CT_SPre is a sequence sPrePr?, sub, sup, e: the base is the
    # last argument, where the other script objects take it first.
    it "emits the arguments in CT_SPre schema order" do
      multiscript = described_class.new(
        Plurimath::Math::Symbols::Symbol.new("2"),
        Plurimath::Math::Symbols::Symbol.new("3"),
        Plurimath::Math::Symbols::Symbol.new("1"),
      )
      omml = Plurimath.xml_engine.dump(
        multiscript.to_omml_without_math_tag(true, options: {}), indent: 2
      )

      expect(Nokogiri::XML(omml).root.element_children.map { |child| child.name.delete_prefix("m:") })
        .to eq(%w[sub sup e])
    end
  end
end
