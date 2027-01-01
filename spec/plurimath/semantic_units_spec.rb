# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::SemanticUnits do
  def unitsml_formula(text)
    Plurimath::Math.parse(text, :unitsml)
  end

  def asciimath_formula(text)
    Plurimath::Math.parse(text, :asciimath)
  end

  describe "registry" do
    it "pins the schema and the verified OpenMath CD symbols" do
      registry = described_class.registry
      expect(registry["schema"]).to eq(described_class::REGISTRY_SCHEMA)
      expect(registry["version"]).to eq(1)
      expect(registry.dig("openmath_cds", "SI_functions1", "symbols"))
        .to include("dim", "unit", "num", "kind")
      expect(registry.dig("openmath_cds", "pmquant", "symbols"))
        .to include("ustd", "uexp", "ucov", "value")
      expect(registry.dig("openmath_cds", "quant1")).to be_nil
      expect(registry.dig("openmath", "notes", "quant1"))
        .to include("quantifiers")
      expect(registry.dig("intent", "unit_property", "name")).to eq(":unit")
      expect(registry.dig("typography", "plane_angle_attached_symbols"))
        .to include("deg")
    end
  end

  describe ".record" do
    it "builds the record for 9.8 unitsml(m/s^2)" do
      formula = asciimath_formula('9.8 "unitsml(m/s^2)"')
      record = described_class.record(formula)
      expect(record).to include(
        "schema" => "plurimath.semantic-units/1",
        "value" => "9.8",
        "scale" => "ratio",
        "uncertainty" => nil,
      )
      expect(record["unit"]).to include(
        "text" => "m/s^2",
        "normalized" => "m/s^2",
        "ucum" => "m.s-2",
      )
      expect(record["unit"]["terms"].map { |term| [term["symbol"], term["power"]] })
        .to eq([["m", "1"], ["s", "-2"]])
      expect(record["unit"]["terms"].map { |term| term["openmath"] }).to eq([
                                                                              { "cd" => "SI_BaseUnits1", "name" => "metre" },
                                                                              { "cd" => "SI_BaseUnits1", "name" => "second" },
                                                                            ])
      expect(record["dimension"]).to include(
        "vector" => { "Length" => "1", "Time" => "-2" },
        "unitsml_id" => "d:acceleration",
        "name" => "acceleration",
        "openmath" => { "cd" => "dimensions1", "name" => "acceleration" },
      )
      expect(record["dimension"]["base_quantities"]).to eq([
                                                             { "dimension" => "Length", "power" => "1",
                                                               "openmath" => { "cd" => "SI_BaseQuantities", "name" => "length" } },
                                                             { "dimension" => "Time", "power" => "-2",
                                                               "openmath" => { "cd" => "SI_BaseQuantities", "name" => "time" } },
                                                           ])
      expect(record["quantity_kind"]).to include(
        "unitsml_id" => "q:acceleration",
        "basis" => "dimension-default",
        "ambiguous" => true,
        "openmath" => nil,
      )
      expect(record["prefixes"]).to eq([])
      expect(record["typography"]).to include(
        "number_unit_spacing" => "space",
        "plane_angle_exception" => false,
      )
      expect(record["intent"]).to eq(
        "unit_property" => ":unit",
        "uncertainty_marker" => nil,
      )
      expect(record["unmapped"]).to include(
        { "field" => "quantity_kind.openmath",
          "id" => "q:acceleration",
          "reason" => "no OpenMath quantity CD symbol mapped" },
      )
      expect(JSON.parse(JSON.generate(record))).to eq(record)
    end

    it "maps kg*m/s^2 to the force quantity and fully mapped annotations" do
      record = described_class.record(unitsml_formula("kg*m/s^2"))
      expect(record["value"]).to be_nil
      expect(record["unit"]).to include(
        "text" => "kg*m/s^2",
        "normalized" => "kg*m/s^2",
        "ucum" => "kg.m.s-2",
      )
      expect(record["unit"]["terms"].first).to include(
        "symbol" => "g",
        "unit_id" => "u:gram",
        "power" => "1",
        "openmath" => { "cd" => "SI_NamedDerivedUnits1", "name" => "gram" },
      )
      expect(record["unit"]["terms"].first["prefix"]).to include(
        "id" => "p:kilo",
        "symbol" => "k",
        "name" => "kilo",
        "base" => 10,
        "power" => 3,
        "openmath" => { "cd" => "units_siprefix1", "name" => "kilo" },
      )
      expect(record["dimension"]).to include(
        "unitsml_id" => "d:force",
        "name" => "force",
        "openmath" => { "cd" => "dimensions1", "name" => "force" },
      )
      expect(record["quantity_kind"]).to include(
        "unitsml_id" => "q:force",
        "name" => "force",
        "basis" => "dimension-default",
        "ambiguous" => true,
        "openmath" => { "cd" => "SI_DerivedQuantities1", "name" => "force" },
      )
      expect(record["unmapped"]).to eq([])
      expect(JSON.parse(JSON.generate(record))).to eq(record)
    end

    it "records prefixes and the area dimension for mm^2" do
      record = described_class.record(unitsml_formula("mm^2"))
      term = record["unit"]["terms"].first
      expect(term).to include(
        "symbol" => "m",
        "power" => "2",
        "openmath" => { "cd" => "SI_BaseUnits1", "name" => "metre" },
      )
      expect(term["prefix"]).to include(
        "id" => "p:milli",
        "name" => "milli",
        "openmath" => { "cd" => "units_siprefix1", "name" => "milli" },
      )
      expect(record["prefixes"].map { |prefix| prefix["id"] }).to eq(["p:milli"])
      expect(record["dimension"]).to include(
        "vector" => { "Length" => "2" },
        "unitsml_id" => "d:area",
        "openmath" => { "cd" => "dimensions1", "name" => "area" },
      )
      expect(record["quantity_kind"]).to include(
        "unitsml_id" => "q:area",
        "openmath" => { "cd" => "SI_DerivedQuantities1", "name" => "area" },
      )
      expect(record["unit"]["ucum"]).to eq("mm2")
    end

    it "records the affine interval scale of degC and its SI quantity kind" do
      record = described_class.record(unitsml_formula("degC"))
      expect(record["scale"]).to eq("interval")
      expect(record["unit"]).to include("text" => "degC", "ucum" => "Cel")
      expect(record["unit"]["terms"].first["openmath"]).to eq(
        { "cd" => "SI_NamedDerivedUnits1", "name" => "degree-Celsius" },
      )
      expect(record["dimension"]).to include(
        "vector" => { "ThermodynamicTemperature" => "1" },
        "openmath" => { "cd" => "dimensions1", "name" => "temperature" },
      )
      expect(record["quantity_kind"]).to include(
        "unitsml_id" => "q:celsius_temperature",
        "basis" => "unit-override",
        "openmath" => { "cd" => "SI_DerivedQuantities1",
                        "name" => "Celsius-temperature" },
      )
      expect(record["typography"]["number_unit_spacing"]).to eq("space")
      expect(record["unmapped"]).to eq([])
    end

    it "attaches plane-angle units without a space" do
      record = described_class.record(unitsml_formula("deg"))
      expect(record["typography"]).to include(
        "number_unit_spacing" => "none",
        "plane_angle_exception" => true,
      )
      expect(record["dimension"]).to include(
        "vector" => { "PlaneAngle" => "1" },
        "unitsml_id" => "d:plane_angle",
        "openmath" => nil,
      )
      expect(record["quantity_kind"]).to include(
        "unitsml_id" => "q:plane_angle",
        "openmath" => { "cd" => "SI_DerivedQuantities1", "name" => "angle" },
      )
    end

    it "records dimensionless derived units with the dimensionless dimension" do
      rad = described_class.record(unitsml_formula("rad"))
      expect(rad["dimension"]).to include(
        "vector" => {},
        "openmath" => { "cd" => "SI_BaseQuantities", "name" => "one" },
      )
      expect(rad["quantity_kind"]).to include(
        "unitsml_id" => "q:plane_angle",
        "openmath" => { "cd" => "SI_DerivedQuantities1", "name" => "angle" },
      )
      sr = described_class.record(unitsml_formula("sr"))
      expect(sr["quantity_kind"]).to include(
        "unitsml_id" => "q:solid_angle",
        "openmath" => { "cd" => "SI_DerivedQuantities1", "name" => "solid-angle" },
      )
    end

    it "maps a dimension expression to its base dimension and vector" do
      record = described_class.record(unitsml_formula("dim_L"))
      expect(record["unit"]["terms"].first).to include(
        "kind" => "dimension",
        "symbol" => "L",
        "dimension_name" => "dim_L",
        "power" => "1",
        "base_dimension" => "Length",
        "openmath" => { "cd" => "SI_BaseQuantities", "name" => "length" },
      )
      expect(record["dimension"]).to include(
        "vector" => { "Length" => "1" },
        "unitsml_id" => "d:length",
        "openmath" => { "cd" => "dimensions1", "name" => "length" },
      )
      expect(record["quantity_kind"]).to be_nil
    end

    it "accepts a unit expression string and the :unitsml type by default" do
      record = described_class.record("m/s^2")
      expect(record["unit"]["text"]).to eq("m/s^2")
      expect(record["value"]).to be_nil
    end

    it "accepts an explicit quantity_kind override" do
      record = described_class.record("m/s^2", quantity_kind: "force")
      expect(record["quantity_kind"]).to include(
        "unitsml_id" => "q:force",
        "basis" => "requested",
        "ambiguous" => false,
        "openmath" => { "cd" => "SI_DerivedQuantities1", "name" => "force" },
      )
    end

    it "records a standard uncertainty without a unit" do
      record = described_class.record(
        asciimath_formula('"ustd(1.230, 0.004)"'),
      )
      expect(record["value"]).to eq("1.230")
      expect(record["unit"]).to be_nil
      expect(record["dimension"]).to be_nil
      expect(record["uncertainty"]).to include(
        "category" => "standard",
        "notation" => "absolute",
        "magnitude" => "0.004",
        "coverage_factor" => nil,
        "coverage_probability" => nil,
        "marker" => "standard-uncertainty(1.230,0.004)",
        "openmath" => { "cd" => "pmquant", "name" => "ustd" },
      )
      expect(record["intent"]).to eq(
        "unit_property" => nil,
        "uncertainty_marker" => "standard-uncertainty(1.230,0.004)",
      )
      expect(record["unmapped"]).to eq([])
    end

    it "records a standard uncertainty with a unit and its $unit marker" do
      record = described_class.record(
        asciimath_formula('"ustd(1.2, 0.1, "unitsml(kg)")"'),
      )
      expect(record["value"]).to eq("1.2")
      expect(record["unit"]["text"]).to eq("kg")
      expect(record["unit"]["terms"].first).to include(
        "symbol" => "g",
        "unit_id" => "u:gram",
        "openmath" => { "cd" => "SI_NamedDerivedUnits1", "name" => "gram" },
      )
      expect(record["unit"]["terms"].first["prefix"]).to include(
        "id" => "p:kilo",
        "openmath" => { "cd" => "units_siprefix1", "name" => "kilo" },
      )
      expect(record["quantity_kind"]).to include(
        "unitsml_id" => "q:mass",
        "basis" => "single-unit-primary",
        "openmath" => { "cd" => "SI_BaseQuantities", "name" => "mass" },
      )
      expect(record["uncertainty"]).to include(
        "marker" => "standard-uncertainty(1.2,0.1,$unit)",
      )
      expect(record["intent"]).to include(
        "unit_property" => ":unit",
        "uncertainty_marker" => "standard-uncertainty(1.2,0.1,$unit)",
      )
      expect(record["unmapped"]).to eq([])
    end

    it "recovers the unit of a measurement result read from MathML" do
      formula = asciimath_formula('"ustd(1.2, 0.1, "unitsml(kg)")"')
      reparsed = Plurimath::Math.parse(formula.to_mathml, :mathml)
      record = described_class.record(reparsed)
      expect(record["unit"]["text"]).to eq("kg")
      expect(record["uncertainty"]).to include(
        "category" => "standard",
        "marker" => "standard-uncertainty(1.2,0.1,$unit)",
      )
    end

    it "records expanded and coverage-interval uncertainties" do
      expanded = described_class.record(
        asciimath_formula('"uexp(10.0, 0.3, 2, 0.95)"'),
      )
      expect(expanded["uncertainty"]).to include(
        "category" => "expanded",
        "magnitude" => "0.3",
        "coverage_factor" => "2",
        "coverage_probability" => "0.95",
        "openmath" => { "cd" => "pmquant", "name" => "uexp" },
      )
      coverage = described_class.record(
        asciimath_formula('"ucov(10.3, 9.9, 10.7, 0.95, shortest)"'),
      )
      expect(coverage["uncertainty"]).to include(
        "category" => "coverage_interval",
        "lower" => "9.9",
        "upper" => "10.7",
        "coverage_probability" => "0.95",
        "interval_kind" => "shortest",
        "marker" => "coverage-interval:shortest(10.3,9.9,10.7,0.95)",
        "openmath" => { "cd" => "pmquant", "name" => "ucov" },
      )
    end

    it "lists unmapped units and prefixes instead of guessing" do
      percent = described_class.record(unitsml_formula("percent"))
      expect(percent["unit"]["terms"].first["openmath"]).to be_nil
      expect(percent["unmapped"]).to include(
        hash_including("field" => "unit.term"),
      )
      fahrenheit = described_class.record(unitsml_formula("degF"))
      expect(fahrenheit["scale"]).to eq("interval")
      expect(fahrenheit["unit"]["terms"].first["openmath"]).to be_nil
      expect(fahrenheit["unmapped"].map { |entry| entry["field"] })
        .to include("unit.term", "quantity_kind.openmath")
    end

    it "refuses unsupported formula shapes with a typed error" do
      expect do
        described_class.record(asciimath_formula("x + 1"))
      end.to raise_error(Plurimath::SemanticUnits::UnsupportedError,
                         /semantic_units/)
    end
  end

  describe ".openmath" do
    it "emits parseable OpenMath components for a value with a unit" do
      result = described_class.openmath(
        asciimath_formula('9.8 "unitsml(m/s^2)"'),
      )
      expect(result["schema"]).to eq("plurimath.semantic-units.openmath/1")
      expect(result["value"]).to eq(
        '<OMOBJ xmlns="http://www.openmath.org/OpenMath"><OMF dec="9.8"/></OMOBJ>',
      )
      expect(result["unit"]).to include(
        '<OMS cd="SI_BaseUnits1" name="metre"/>',
      )
      expect(result["unit"]).to include(
        '<OMA><OMS cd="arith1" name="power"/>' \
        '<OMS cd="SI_BaseUnits1" name="second"/><OMI>-2</OMI></OMA>',
      )
      expect(result["dimension"]).to include(
        '<OMS cd="SI_BaseQuantities" name="length"/>',
      )
      expect(result["dimension"]).to include(
        '<OMS cd="SI_BaseQuantities" name="time"/>',
      )
      expect(result["uncertainty"]).to be_nil
      %w[value unit dimension].each do |key|
        expect(Openmath.parse(result[key], version: 2)).not_to be_nil
      end
    end

    it "composes a prefix through units_ops1/prefix" do
      result = described_class.openmath(unitsml_formula("mm^2"))
      expect(result["unit"]).to include(
        '<OMA><OMS cd="units_ops1" name="prefix"/>' \
        '<OMS cd="units_siprefix1" name="milli"/>' \
        '<OMS cd="SI_BaseUnits1" name="metre"/></OMA>',
      )
      expect(result["unit"]).to include(
        '<OMA><OMS cd="arith1" name="power"/>',
      )
      expect(result["unit"]).to include("<OMI>2</OMI>")
      expect(Openmath.parse(result["unit"], version: 2)).not_to be_nil
    end

    it "emits a ustd application the openmath evaluator evaluates" do
      result = described_class.openmath(
        asciimath_formula('"ustd(1.230, 0.004)"'),
      )
      xml = result["uncertainty"]
      expect(xml).to include(
        '<OMS cdbase="http://www.plurimath.org/cd" cd="pmquant" name="ustd"/>',
      )
      evaluated = Plurimath::Math.parse(xml, :openmath).evaluate
      expect(evaluated.value).to eq(1.23)
      expect(evaluated.quantity.category).to eq(:standard)
      expect(evaluated.quantity.magnitude).to eq(0.004)
    end

    it "emits uexp with coverage factor and probability" do
      result = described_class.openmath(
        asciimath_formula('"uexp(10.0, 0.3, 2, 0.95)"'),
      )
      evaluated = Plurimath::Math.parse(result["uncertainty"], :openmath)
        .evaluate
      expect(evaluated.quantity.category).to eq(:expanded)
      expect(evaluated.quantity.coverage_factor).to eq(2)
      expect(evaluated.quantity.coverage_probability).to eq(0.95)
    end

    it "emits ucov with endpoints and the interval kind string" do
      result = described_class.openmath(
        asciimath_formula('"ucov(10.3, 9.9, 10.7, 0.95, shortest)"'),
      )
      expect(result["uncertainty"]).to include("<OMSTR>shortest</OMSTR>")
      evaluated = Plurimath::Math.parse(result["uncertainty"], :openmath)
        .evaluate
      expect(evaluated.quantity.category).to eq(:coverage)
      expect([evaluated.quantity.lower, evaluated.quantity.upper])
        .to eq([9.9, 10.7])
      expect(evaluated.quantity.interval_kind).to eq("shortest")
    end

    it "omits a component whose symbols have no OpenMath mapping" do
      result = described_class.openmath(unitsml_formula("degF"))
      expect(result["unit"]).to be_nil
      expect(result["dimension"]).not_to be_nil
    end
  end

  describe ".annotate_mathml" do
    def element_signature(node)
      [node.name,
       node.attributes.except("intent"),
       node.nodes.filter_map do |child|
         if child.is_a?(Plurimath::XmlNode)
           element_signature(child)
         elsif !child.strip.empty?
           child
         end
       end]
    end

    def intent_elements(node, found = [])
      found << node if node["intent"] == ":unit"
      node.nodes.each do |child|
        intent_elements(child, found) if child.is_a?(Plurimath::XmlNode)
      end
      found
    end

    it "adds intent=:unit to the unit mrow of a value with a unit" do
      formula = asciimath_formula('9.8 "unitsml(m/s^2)"')
      original = formula.to_mathml
      annotated = described_class.annotate_mathml(formula)
      expect(annotated).to include('intent=":unit"')
      original_root = Plurimath::XmlNode.parse(original)
      annotated_root = Plurimath::XmlNode.parse(annotated)
      expect(element_signature(annotated_root))
        .to eq(element_signature(original_root))
      units = intent_elements(annotated_root)
      expect(units.length).to eq(1)
      expect(units.first.name).to eq("mrow")
    end

    it "annotates the arg=unit mrow of a measurement result" do
      formula = asciimath_formula('"ustd(1.2, 0.1, "unitsml(kg)")"')
      annotated = described_class.annotate_mathml(formula)
      root = Plurimath::XmlNode.parse(annotated)
      unit = intent_elements(root).first
      expect(unit).not_to be_nil
      expect(unit["arg"]).to eq("unit")
      expect(annotated).to include(
        'intent="standard-uncertainty(1.2,0.1,$unit)"',
      )
    end

    it "returns the MathML unchanged when the formula has no unit" do
      formula = asciimath_formula('"ustd(1.230, 0.004)"')
      expect(described_class.annotate_mathml(formula))
        .to eq(formula.to_mathml)
    end
  end

  describe "format coverage" do
    it "keeps the unit record while the writers render the unit" do
      formula = asciimath_formula('9.8 "unitsml(m/s^2)"')
      record = described_class.record(formula)
      expect(formula.to_asciimath).to eq("9.8 rm(m) * rm(s)^(- 2)")
      expect(formula.to_latex).to eq("9.8 \\mathrm{m} \\cdot \\mathrm{s}^{- 2}")
      expect(formula.to_unicodemath).to eq("9.8 \\mupm ⋅ \\mups^(− 2)")
      expect(formula.to_html).to include("m &#x22c5; s")
      expect(formula.to_mathml).to include("<mn>9.8</mn>")
      expect(formula.to_omml).to include("m")
      expect(record["unit"]["text"]).to eq("m/s^2")
    end
  end
end
