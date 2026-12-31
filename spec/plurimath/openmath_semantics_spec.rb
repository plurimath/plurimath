# frozen_string_literal: true

require "spec_helper"

# MathML <semantics> annotations: presentation ↔ strict Content MathML ↔
# OpenMath round-trips, attribute and structured-content preservation, and
# emission of application/openmath+xml and contentequiv MathML-Content
# annotations from the model.
RSpec.describe "Plurimath MathML semantics annotations" do # rubocop:disable RSpec/DescribeClass
  def read_mathml(body)
    Plurimath::Math.parse(
      "<math xmlns='http://www.w3.org/1998/Math/MathML'>#{body}</math>",
      :mathml,
    )
  end

  def semantics_of(formula)
    formula.value.first
  end

  let(:openmath_plus_x_one) do
    '<OMA xmlns="http://www.openmath.org/OpenMath">' \
      '<OMS cd="arith1" name="plus"/><OMV name="x"/><OMI>1</OMI></OMA>'
  end

  let(:content_plus_x_one) do
    '<apply><csymbol cd="arith1" name="plus"/><ci>x</ci><cn>1</cn></apply>'
  end

  describe "reading annotations" do
    it "preserves encoding, key attributes and structured annotation content" do
      formula = read_mathml(
        "<semantics><mi>x</mi>" \
        "<annotation-xml cd='mathmlkeys' name='contentequiv' encoding='MathML-Content'>" \
        "<apply><csymbol cd='arith1' name='plus'/><ci>x</ci><cn>1</cn></apply>" \
        "</annotation-xml>" \
        "<annotation encoding='application/x-tex' definitionURL='http://example.org/tex'>" \
        "{{x}}+1</annotation></semantics>",
      )
      semantics = semantics_of(formula)
      entries = semantics.annotations

      expect(entries.map { |entry| entry[:tag] })
        .to eq(%w[annotation annotation-xml])
      expect(entries.first[:attributes])
        .to include("encoding" => "application/x-tex",
                    "definitionURL" => "http://example.org/tex")
      expect(entries.last[:attributes]).to include(
        "encoding" => "MathML-Content", "cd" => "mathmlkeys",
        "name" => "contentequiv"
      )
      expect(entries.last[:xml]).to include("<apply>", "<ci>x</ci>")
      expect(semantics.contentequiv?).to be(true)
      expect(semantics.content_annotation).not_to be_nil
    end

    it "writes the preserved attributes and structured annotation content" do
      formula = read_mathml(
        "<semantics><mi>x</mi>" \
        "<annotation-xml cd='mathmlkeys' name='contentequiv' encoding='MathML-Content'>" \
        "<apply><csymbol cd='arith1' name='plus'/><ci>x</ci><cn>1</cn></apply>" \
        "</annotation-xml>" \
        "<annotation encoding='application/x-tex' definitionURL='http://example.org/tex'>" \
        "{{x}}+1</annotation></semantics>",
      )
      written = formula.to_mathml

      expect(written).to include('encoding="MathML-Content"')
      expect(written).to include('cd="mathmlkeys"')
      expect(written).to include('name="contentequiv"')
      expect(written).to include("<apply>")
      expect(written).to include("<ci>x</ci>")
      expect(written).to include('encoding="application/x-tex"')
      expect(written).to include('definitionURL="http://example.org/tex"')
    end

    it "reads the contentequiv key from a definitionURL" do
      formula = read_mathml(
        "<semantics><mi>x</mi>" \
        "<annotation-xml definitionURL='http://www.openmath.org/cd/mathmlkeys.ocd#contentequiv' " \
        "encoding='MathML-Content'><ci>x</ci></annotation-xml></semantics>",
      )
      semantics = semantics_of(formula)

      expect(semantics.contentequiv?).to be(true)
      expect(formula.to_mathml)
        .to include("definitionURL=\"http://www.openmath.org/cd/mathmlkeys.ocd#contentequiv\"")
    end

    it "reads an application/openmath+xml annotation as an OpenMath object" do
      formula = read_mathml(
        "<semantics><mi>x</mi>" \
        "<annotation-xml encoding='application/openmath+xml'>" \
        "#{openmath_plus_x_one}</annotation-xml></semantics>",
      )
      semantics = semantics_of(formula)

      expect(semantics.openmath_annotation).not_to be_nil
      expect(semantics.openmath_annotation_object).to be_a(Openmath::V2::Omobj)
      expect(semantics.to_openmath).to include('cd="arith1" name="plus"')
      expect(semantics.to_content_mathml)
        .to include('<csymbol cd="arith1" name="plus"/>')
      expect(formula.to_asciimath).to eq("x")
    end

    it "accepts an OMOBJ-wrapped application/openmath+xml annotation" do
      wrapped = '<OMOBJ xmlns="http://www.openmath.org/OpenMath">' \
                '<OMA><OMS cd="arith1" name="plus"/><OMV name="x"/><OMI>1</OMI></OMA>' \
                "</OMOBJ>"
      formula = read_mathml(
        "<semantics><mi>x</mi>" \
        "<annotation-xml encoding='application/openmath+xml'>#{wrapped}</annotation-xml>" \
        "</semantics>",
      )

      expect(semantics_of(formula).to_openmath)
        .to include('cd="arith1" name="plus"')
    end
  end

  describe "semantic round-trips" do
    it "round-trips presentation → OpenMath → strict Content MathML → presentation" do
      formula = read_mathml(
        "<semantics><mrow><mi>x</mi><mo>+</mo><mn>1</mn></mrow>" \
        "<annotation-xml encoding='application/openmath+xml'>" \
        "#{openmath_plus_x_one}</annotation-xml></semantics>",
      )
      openmath = formula.to_openmath
      content = formula.to_content_mathml

      expect(openmath).to include('cd="arith1" name="plus"')
      expect(content).to include('<csymbol cd="arith1" name="plus"/>')
      expect(content).to include("<ci>x</ci>")
      expect(content).to include("<cn>1</cn>")

      reparsed_openmath = Plurimath::Math.parse(openmath, :openmath)
      reparsed_content = Plurimath::Math.parse(content, :content_mathml)
      expect(reparsed_openmath.evaluate(x: 2).value).to eq(3)
      expect(reparsed_content.evaluate(x: 2).value).to eq(3)
      expect(reparsed_content.to_asciimath).to eq("x + 1")
    end

    it "uses the MathML-Content annotation for OpenMath and strict Content MathML" do
      formula = read_mathml(
        "<semantics><mi>y</mi>" \
        "<annotation-xml encoding='MathML-Content'>#{content_plus_x_one}</annotation-xml>" \
        "</semantics>",
      )
      openmath = formula.to_openmath

      expect(openmath).to include('cd="arith1"', 'name="plus"')
      expect(formula.to_content_mathml).to include('<csymbol cd="arith1" name="plus"/>')
      expect(Plurimath::Math.parse(openmath, :openmath).evaluate(x: 4).value).to eq(5)
    end

    it "prefers the application/openmath+xml annotation over MathML-Content" do
      formula = read_mathml(
        "<semantics><mi>x</mi>" \
        "<annotation-xml encoding='MathML-Content'>" \
        "<apply><csymbol cd='arith1' name='times'/><ci>x</ci><cn>2</cn></apply>" \
        "</annotation-xml>" \
        "<annotation-xml encoding='application/openmath+xml'>" \
        "#{openmath_plus_x_one}</annotation-xml></semantics>",
      )

      expect(formula.to_openmath).to include('cd="arith1" name="plus"')
      expect(formula.to_content_mathml).to include('name="plus"')
    end

    it "falls back to the presentation child when no semantic annotation exists" do
      formula = read_mathml(
        "<semantics><mrow><mi>x</mi><mo>+</mo><mn>1</mn></mrow>" \
        "<annotation encoding='application/x-tex'>x+1</annotation></semantics>",
      )

      expect(formula.to_openmath).to include('cd="arith1" name="plus"')
      expect(formula.to_content_mathml).to include('name="plus"')
      expect(formula.to_asciimath).to eq("x + 1")
    end

    it "refuses a malformed semantic annotation with a typed error" do
      formula = read_mathml(
        "<semantics><mi>x</mi>" \
        "<annotation-xml encoding='application/openmath+xml'><IMA/></annotation-xml>" \
        "</semantics>",
      )

      expect { formula.to_openmath }
        .to raise_error(Plurimath::Openmath::UnsupportedError)
    end
  end

  describe "emitting semantics annotations" do
    it "wraps presentation MathML with openmath and contentequiv annotations" do
      formula = Plurimath::Math.parse("x + 1", :asciimath)
      mathml = formula.to_mathml(semantics: true)

      expect(mathml).to include("<semantics>")
      expect(mathml).to include('encoding="application/openmath+xml"')
      expect(mathml).to include("<OMOBJ")
      expect(mathml).to include('cd="mathmlkeys" name="contentequiv" encoding="MathML-Content"')
      expect(mathml).to include('<csymbol cd="arith1" name="plus"/>')

      reparsed = Plurimath::Math.parse(mathml, :mathml)
      expect(reparsed.to_asciimath).to eq("x + 1")
      semantics = semantics_of(reparsed)
      expect(semantics.openmath_annotation).not_to be_nil
      expect(semantics.contentequiv?).to be(true)
      expect(Plurimath::Math.parse(reparsed.to_openmath, :openmath).evaluate(x: 2).value).to eq(3)
      expect(Plurimath::Math.parse(reparsed.to_content_mathml, :content_mathml).evaluate(x: 2).value).to eq(3)
    end

    it "emits nothing extra by default" do
      formula = Plurimath::Math.parse("x + 1", :asciimath)

      expect(formula.to_mathml).not_to include("<semantics>")
    end

    it "returns plain presentation MathML when the model cannot convert" do
      formula = Plurimath::Math.parse('"ustd(1.230, 0.004)"', :asciimath)
      mathml = formula.to_mathml(semantics: true)

      expect(mathml).to include("<math")
      expect(mathml).not_to include("application/openmath+xml")
    end

    it "round-trips an OpenMath-sourced formula through annotations" do
      formula = Plurimath::Math.parse(
        '<OMOBJ xmlns="http://www.openmath.org/OpenMath">' \
        '<OMA><OMS cd="arith1" name="times"/><OMV name="x"/><OMI>2</OMI></OMA></OMOBJ>',
        :openmath,
      )
      mathml = formula.to_mathml(semantics: true)
      reparsed = Plurimath::Math.parse(mathml, :mathml)

      expect(reparsed.to_openmath).to include('cd="arith1" name="times"')
      expect(reparsed.to_openmath).to include('name="times"')
    end

    it "round-trips a Content MathML-sourced formula through annotations" do
      formula = Plurimath::Math.parse(
        '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
        "<apply><plus/><ci>x</ci><cn>2</cn></apply></math>",
        :content_mathml,
      )
      mathml = formula.to_mathml(semantics: true)

      expect(mathml).to include('encoding="application/openmath+xml"')
      expect(mathml).to include('name="contentequiv"')
      reparsed = Plurimath::Math.parse(mathml, :mathml)
      expect(Plurimath::Math.parse(reparsed.to_openmath, :openmath).evaluate(x: 3).value).to eq(5)
    end

    it "honors the Content MathML version for semantic annotations" do
      formula = Plurimath::Math.parse("x + 1", :asciimath)
      mathml = formula.to_mathml(semantics: true)
      expect(mathml).to include('version="2.0"')
    end
  end

  describe "structure preservation through model round-trips" do
    it "keeps annotation metadata in hash and JSON round-trips" do
      formula = read_mathml(
        "<semantics><mi>x</mi>" \
        "<annotation-xml encoding='MathML-Content' cd='mathmlkeys' name='contentequiv'>" \
        "<ci>x</ci></annotation-xml></semantics>",
      )
      semantics = semantics_of(formula)
      [semantics.class.from_hash(semantics.to_hash),
       semantics.class.from_json(semantics.to_json)].each do |copy|
        expect(copy.annotation_meta).to eq(semantics.annotation_meta)
        expect(copy).to eq(semantics)
        expect(copy.to_mathml_without_math_tag(false, options: {}).to_xml)
          .to include('encoding="MathML-Content"')
      end
    end
  end
end
