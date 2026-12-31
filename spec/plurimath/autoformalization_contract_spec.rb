# frozen_string_literal: true

require "spec_helper"
require "support/autoformalization_schema"
require "json"

RSpec.describe "Autoformalization contract artifacts" do # rubocop:disable RSpec/DescribeClass
  def docs_json(name)
    JSON.parse(File.read(File.expand_path("../../docs/#{name}", __dir__)))
  end

  def schema
    docs_json("autoformalization.schema.json")
  end

  def tools
    docs_json("autoformalization-tools.json")
  end

  def call(document)
    Plurimath::Autoformalization::Request.call(JSON.generate(document))
  end

  def base(operation, fields)
    {
      "schema" => Plurimath::Autoformalization::SCHEMA,
      "operation" => operation,
    }.merge(fields)
  end

  def validate!(root, value, schema_node = root)
    AutoformalizationSchema.validate!(schema_node, value, root)
  end

  it "publishes a JSON Schema document with request and response definitions" do
    expect(schema.fetch("$schema")).to eq(
      "https://json-schema.org/draft/2020-12/schema",
    )
    expect(schema.fetch("$id")).to eq("urn:plurimath:autoformalization:1")
    defs = schema.fetch("$defs")
    expect(defs.keys).to include(
      "request", "response", "normalizeRequest", "parseLeanRequest",
      "alignRequest", "normalizeResult", "parseLeanResult", "alignResult",
      "leanStatement", "structure", "check", "difference", "diagnostic",
      "requestError"
    )
    expect(defs.fetch("check").fetch("properties").fetch("name").fetch("enum"))
      .to eq(Plurimath::Autoformalization::Alignment::CHECK_NAMES)
  end

  it "validates real requests and responses against the schema" do
    requests = [
      base("normalize", "text" => "x^2", "notation" => "asciimath"),
      base("normalize", "text" => "\\frac{a}{b}", "notation" => "latex",
                        "targets" => %w[latex asciimath]),
      base("parse_lean", "lean" => "theorem t (x : ℝ) : x = x := by rfl"),
      base("align", "informal" => "\\forall x \\in \\mathbb{R}, x^2 \\ge 0",
                    "notation" => "latex",
                    "lean" => "theorem sq (x : ℝ) : x ^ 2 ≥ 0 := by sorry"),
      base("align", "informal" => "\\forall x \\in \\mathbb{R}, x^2 \\ge 0",
                    "notation" => "latex",
                    "lean" => "theorem sq (x : ℝ) : x ^ 2 > 0 := by sorry"),
      base("align", "informal" => "x = x", "notation" => "latex",
                    "lean" => "def double (n : Nat) : Nat := 2 * n"),
      base("normalize", "text" => "x", "notation" => "asciimath",
                        "targets" => ["pma"]),
    ]
    requests.each do |document|
      validate!(schema, document)
      response = JSON.parse(call(document))
      validate!(schema, response)
    end

    malformed = JSON.parse(Plurimath::Autoformalization::Request.call("{"))
    validate!(schema, malformed)
    expect(malformed["error"]["code"]).to eq("invalid_request")
  end

  it "validates the parse_lean and normalize result branches precisely" do
    parse_lean = JSON.parse(call(base("parse_lean", "lean" => "x = x")))
    validate!(schema, parse_lean)
    normalize = JSON.parse(call(base("normalize", "text" => "x^2",
                                                  "notation" => "asciimath")))
    validate!(schema, normalize)
    align = JSON.parse(call(base(
                              "align",
      "informal" => "x^2 \\ge 0", "notation" => "latex",
      "lean" => "theorem sq (x : ℝ) : x ^ 2 ≥ 0 := by sorry"
                            )))
    validate!(schema, align)
    expect(align["result"]["status"]).to eq("aligned")
    expect(align["result"]["lean"]["structure"]["quantifier_kinds"])
      .to eq(["forall"])
  end

  it "publishes neutral agent tool definitions for the three operations" do
    expect(tools.fetch("schema")).to eq("plurimath.llm-tools/1")
    expect(tools.fetch("contract")).to eq(
      Plurimath::Autoformalization::SCHEMA,
    )
    expect(tools.fetch("request_schema")).to eq("autoformalization.schema.json")
    expect(tools.fetch("guidance")).not_to be_empty
    names = tools.fetch("tools").map { |tool| tool.fetch("name") }
    expect(names).to eq(
      %w[plurimath_normalize plurimath_parse_lean plurimath_align],
    )
    samples = {
      "plurimath_normalize" => {
        "text" => "x^2", "notation" => "asciimath",
        "targets" => %w[asciimath latex mathml]
      },
      "plurimath_parse_lean" => {
        "lean" => "theorem t (x : ℝ) : x = x := by rfl",
      },
      "plurimath_align" => {
        "informal" => "x^2 \\ge 0", "notation" => "latex",
        "lean" => "theorem t (x : ℝ) : x ^ 2 ≥ 0 := by sorry"
      },
    }
    tools.fetch("tools").each do |tool|
      input_schema = tool.fetch("input_schema")
      expect(input_schema.fetch("additionalProperties")).to be(false)
      validate!(input_schema, samples.fetch(tool.fetch("name")), input_schema)
    end
  end

  it "documents the contract, limits and failure taxonomy" do
    doc = File.read(File.expand_path("../../docs/autoformalization.adoc", __dir__))
    expect(doc).to include("plurimath.autoformalization/1")
    expect(doc).to include("forward_shadow", "backward_shadow")
    expect(doc).to include("unsupported_unit_expression")
    expect(doc).to include("autoformalization.schema.json")
    expect(doc).to include("Limits and honest caveats")
  end
end
