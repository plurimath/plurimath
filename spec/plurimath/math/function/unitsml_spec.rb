require "spec_helper"

RSpec.describe Plurimath::Math::Function::Unitsml do
  describe "Plurimath::Math.parse with :unitsml" do
    subject(:formula) { Plurimath::Math.parse("m", :unitsml) }

    it "returns a Formula holding the Unitsml function and the input string" do
      expect(formula).to be_a(Plurimath::Math::Formula)
      expect(formula.value.map(&:class)).to eq([described_class])
      expect(formula.value.first.text).to eq("m")
      expect(formula.input_string).to eq("m")
    end

    it "writes directly to the other formats" do
      formula = Plurimath::Math.parse("m*s^-2", :unitsml)
      expect(formula.to_asciimath).to eq("rm(m) * rm(s)^(- 2)")
      expect { formula.to_latex }.not_to raise_error
      expect { formula.to_mathml }.not_to raise_error
      expect { formula.to_omml }.not_to raise_error
      expect { formula.to_html }.not_to raise_error
    end
  end

  describe "a unit expression the unitsml gem cannot read" do
    # OIML R60's load cell verification interval: a quantity the document
    # defines, not a unit any catalogue lists (plurimath#392).
    let(:message) do
      Plurimath::Math.parse('"unitsml(v)"', :asciimath)
    rescue Plurimath::Math::UnitsmlParseError => e
      e.message
    end

    it "raises UnitsmlParseError from an asciimath unitsml call" do
      expect { Plurimath::Math.parse('0.5 "unitsml(v)"', :asciimath) }
        .to raise_error(Plurimath::Math::UnitsmlParseError)
    end

    it "is a ParseError, so Math.parse passes it on and callers rescuing ParseError still catch it" do
      expect { Plurimath::Math.parse('"unitsml(v)"', :asciimath) }
        .to raise_error(Plurimath::Math::ParseError,
                        /The unit expression `v` in unitsml\(v\) cannot be read as UnitsML\./)
    end

    it "names the expression and carries the unitsml gem's reason" do
      expect(message).to include("The unit expression `v` in unitsml(v) cannot be read as UnitsML.")
      expect(message).to include(Unitsml::Errors::ParseError.new("v").message)
    end

    it "says where a unit comes from and where a document-defined quantity goes" do
      expect(message).to include("https://github.com/unitsml/unitsdb")
      expect(message).to include("is written as math, not inside unitsml()")
    end

    it "does not point at the plurimath issue tracker: the expression is the caller's" do
      expect(message).not_to include("issue tracker")
    end

    it "raises the same error from the :unitsml parse type" do
      expect { Plurimath::Math.parse("v", :unitsml) }
        .to raise_error(Plurimath::Math::UnitsmlParseError)
    end

    it "raises it when a node built from a hash first reads its text" do
      node = described_class.from_hash("text" => "v", "input_string" => "v")

      expect { node.to_mathml_without_math_tag(nil, options: {}) }
        .to raise_error(Plurimath::Math::UnitsmlParseError)
    end

    it "leaves every symbol the database knows readable" do
      ["m", "km/h", "degC", "um", "m*s^-2", "km^2"].each do |unit|
        expect { Plurimath::Math.parse(unit, :unitsml) }.not_to raise_error
      end
    end
  end

  describe ".unreadable_errors" do
    it "lists what the unitsml gem raises for text it cannot read" do
      expect(described_class.unreadable_errors).to include(Unitsml::Errors::ParseError)
      expect(described_class.unreadable_errors).to all(be <= StandardError)
    end
  end
end
