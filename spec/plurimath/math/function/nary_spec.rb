require "spec_helper"

RSpec.describe Plurimath::Math::Function::Nary do
  describe ".to_omml hide flags" do
    # ECMA-376 ST_OnOff spells its values on and off.
    it "writes a limit that has no argument as hidden" do
      nary = described_class.new(
        Plurimath::Math::Symbols::Sum.new,
        nil,
        nil,
        Plurimath::Math::Symbols::Symbol.new("x"),
      )
      omml = Plurimath.xml_engine.dump(
        nary.to_omml_without_math_tag(true, options: {}).first, indent: 2
      )

      expect(omml).to include('<m:subHide m:val="on"/>')
      expect(omml).to include('<m:supHide m:val="on"/>')
    end
  end
end
