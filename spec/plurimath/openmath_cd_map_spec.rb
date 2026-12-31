# frozen_string_literal: true

require "spec_helper"

# The pinned Plurimath model → OpenMath CD map: the data file, the Writer's
# canonical symbols, the Converter's legacy-spelling resolution, and the
# binding-table integration.
RSpec.describe Plurimath::Openmath::CdMap do
  let(:data) { described_class::DATA }

  def openmath(body)
    %(<OMOBJ xmlns="http://www.openmath.org/OpenMath">#{body}</OMOBJ>)
  end

  it "pins the mapping data with its schema and provenance" do
    expect(data.fetch("schema")).to eq("plurimath-openmath-cd-map/1")
    expect(data.fetch("version")).to eq(1)
    expect(data.fetch("source")).to include("mathml4")
    expect(described_class::ENTRIES.size).to eq(53)
    expect(described_class::OPERATIONS.size).to eq(53)
    expect(described_class::CLASSES.size).to be > 50
  end

  it "maps every entry to a Plurimath class that exists" do
    described_class::ENTRIES.each do |key, entry|
      cd, name = key.split("/", 2)
      expect(described_class.canonical_key(cd, name)).to eq(key)
      expect(described_class.entry(cd, name)).to eq(entry)
      expect(described_class.operation_key(entry.fetch("operation"))).to eq(key)
      entry.fetch("classes", []).each do |klass|
        prefix = klass.fetch("kind") == "symbol" ? "Symbols" : "Function"
        constant = "Plurimath::Math::#{prefix}::#{klass.fetch('name')}"
        expect(Object.const_defined?(constant)).to be(true), "#{key}: #{constant}"
      end
    end
  end

  it "resolves legacy spellings to their canonical symbol" do
    {
      %w[arith1 divided_by] => "arith1/divide",
      %w[arith1 max] => "minmax1/max",
      %w[arith1 min] => "minmax1/min",
      %w[linalg3 determinant] => "linalg1/determinant",
      %w[arith1 plus] => "arith1/plus",
    }.each do |(cd, name), expected|
      expect(described_class.canonical_key(cd, name)).to eq(expected)
    end
    expect(described_class.canonical_key("nosuchcd", "f")).to be_nil
  end

  it "resolves the operation bindings through the openmath binding table" do
    expect(described_class.binding_key("arith1", "plus")).to eq("arith1/plus")
    expect(described_class.binding_key("arith1", "divide")).to eq("arith1/divided_by")
    expect(described_class.binding_key("minmax1", "max")).to eq("arith1/max")
    expect(described_class.binding_key("linalg1", "determinant")).to eq("linalg3/determinant")
    expect(described_class.binding_key("arith1", "divided_by")).to eq("arith1/divided_by")
    expect(described_class.binding_key("transc1", "sin")).to be_nil
  end

  it "writes canonical CD symbols and reads legacy spellings back" do
    formula = Plurimath::Math.parse("1/4", :asciimath)
    xml = formula.to_openmath
    expect(xml).to include('cd="arith1" name="divide"')
    expect(Plurimath::Math.parse(xml, :openmath).evaluate.value).to eq(Rational(1, 4))

    legacy = Plurimath::Math.parse(
      openmath('<OMA><OMS cd="arith1" name="divided_by"/><OMI>1</OMI><OMI>4</OMI></OMA>'),
      :openmath,
    )
    expect(legacy.evaluate.value).to eq(Rational(1, 4))
  end

  it "writes the mapped transcendental and root functions" do
    {
      "sin(x)" => %w[transc1 sin],
      "cos(x)" => %w[transc1 cos],
      "exp(x)" => %w[transc1 exp],
      "ln(x)" => %w[transc1 ln],
      "abs(x)" => %w[arith1 abs],
      "floor(x)" => %w[rounding1 floor],
      "ceil(x)" => %w[rounding1 ceiling],
      "sqrt(x)" => %w[arith1 root],
    }.each do |source, (cd, name)|
      formula = Plurimath::Math.parse(source, :asciimath)
      xml = formula.to_openmath
      expect(xml).to include(%(cd="#{cd}" name="#{name}")), source
      parsed = Plurimath::Math.parse(xml, :openmath)
      expect(parsed.evaluate(x: 1).value).to eq(formula.evaluate(x: 1).value), source
    end
  end

  it "writes max and min as the MathML 4 minmax1 symbols and reads arith1 back" do
    formula = Plurimath::Math.parse("max(1, 2)", :asciimath)
    expect(formula.to_openmath).to include('cd="minmax1" name="max"')
    legacy = Plurimath::Math.parse(
      openmath('<OMA><OMS cd="arith1" name="max"/><OMI>1</OMI><OMI>4</OMI><OMI>2</OMI></OMA>'),
      :openmath,
    )
    expect(legacy.evaluate.value).to eq(4)
  end

  it "reports unmapped model classes" do
    report = described_class.report
    expect(report.fetch("entries")).to eq(53)
    expect(report.fetch("mapped_classes")).to eq(described_class::CLASSES.size)
    expect(report.fetch("unmapped").fetch("total")).to be > 0
    expect(report.fetch("unmapped").fetch("functions")).to include("Plurimath::Math::Function::Int")
    expect(described_class.unmapped_classes).to all(satisfy { |klass| !described_class.mapped_class?(klass) })
  end

  it "reports no drift against the pinned official CDs when the catalog is available" do
    skip "openmath gem without Openmath::CD::Catalog" unless defined?(Openmath::CD::Catalog)

    expect(described_class.drift).to eq([])
  end
end
