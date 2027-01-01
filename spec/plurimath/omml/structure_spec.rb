# frozen_string_literal: true

require "spec_helper"
require "yaml"
require "support/omml_structure"

RSpec.describe OmmlStructure do
  let(:path) do
    File.expand_path("../../fixtures/omml/structure_corpus.yml", __dir__)
  end
  let(:corpus) { YAML.safe_load_file(path, aliases: false) }
  let(:cases) { corpus.fetch("cases") }
  let(:namespace) { OmmlStructure::MATH_NS }

  def render(kase)
    formula = Plurimath::Math.parse(kase.fetch("input").dup,
                                    kase.fetch("format").to_sym)
    method = (kase["method"] || "to_omml").to_sym
    kwargs = (kase["kwargs"] || {}).transform_keys(&:to_sym)
    formula.public_send(method, **kwargs)
  end

  it "covers every construct in scope with conformant writer output" do
    covered = cases.flat_map { |kase| kase.fetch("constructs") }.uniq
    expect(covered).to include(
      *%w[func limLow limUpp eqArr m phant borderBox rPr],
    )

    cases.each do |kase|
      violations = described_class.violations(render(kase))
      expect(violations)
        .to eq([]), "#{kase.fetch('id')}: #{violations.join('; ')}"
    end
  end

  it "records each known divergence with the violations it still produces" do
    divergences = corpus.fetch("known_divergences")

    expect(divergences.map { |divergence| divergence.fetch("id") }).to contain_exactly(
      "mpadded-zero-tags", "linebreak-br"
    )
    divergences.each do |divergence|
      violations = described_class.violations(render(divergence))
      expect(violations)
        .to eq(divergence.fetch("violations")), divergence.fetch("id")
      expect(divergence.fetch("frozen_expectations")).not_to be_empty
    end
  end

  def omath(xml)
    %(<m:oMath xmlns:m="#{namespace}" xmlns:w="#{OmmlStructure::WORD_NS}">#{xml}</m:oMath>)
  end

  def run_node(text)
    "<m:r><m:t>#{text}</m:t></m:r>"
  end

  it "reports an element with no namespace" do
    xml = omath("<m:phant><zeroWid m:val=\"on\"/><m:e>#{run_node('x')}</m:e></m:phant>")

    expect(described_class.violations(xml)).to include("namespace: zeroWid: nil")
  end

  it "reports a child sequence out of schema order and a missing required child" do
    out_of_order = omath(
      "<m:phant><m:phantPr><m:zeroAsc m:val=\"on\"/><m:zeroWid m:val=\"on\"/></m:phantPr><m:e>#{run_node('x')}</m:e></m:phant>",
    )
    missing = omath("<m:limLow><m:limLowPr/><m:e>#{run_node('x')}</m:e></m:limLow>")

    expect(described_class.violations(out_of_order))
      .to include(a_string_starting_with("sequence: phantPr:"))
    expect(described_class.violations(missing))
      .to include(a_string_starting_with("sequence: limLow:"))
  end

  it "reports an m:val outside the ST_* enumeration" do
    xml = omath(
      "<m:phant><m:phantPr><m:show m:val=\"yes\"/></m:phantPr><m:e>#{run_node('x')}</m:e></m:phant>",
    )

    expect(described_class.violations(xml))
      .to include('attribute: show m:val="yes" not in ["on", "off", "0", "1", "true", "false"]')
  end

  it "reports a run child that is neither run content nor in the property order" do
    xml = omath(%(<m:r><m:t>x</m:t><m:rPr><m:sty m:val="p"/></m:rPr></m:r>))

    expect(described_class.violations(xml))
      .to include(a_string_starting_with("sequence: r:"))
  end

  it "reports malformed XML as a strict violation instead of raising" do
    violations = described_class.violations("<m:oMath xmlns:m=\"#{namespace}\">")

    expect(violations).not_to be_empty
    expect(violations).to all(start_with("strict: "))
  end

  it "accepts the schema's optional children and repetitions" do
    xml = omath(
      "<m:eqArr><m:eqArrPr><m:baseJc m:val=\"center\"/><m:maxDist m:val=\"on\"/><m:ctrlPr><w:rPr/></m:ctrlPr></m:eqArrPr><m:e>#{run_node('a')}</m:e><m:e>#{run_node('b')}</m:e></m:eqArr>",
    )

    expect(described_class.violations(xml)).to eq([])
  end
end
