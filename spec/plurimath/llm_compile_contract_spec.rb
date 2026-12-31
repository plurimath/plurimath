# frozen_string_literal: true

require "spec_helper"
require "support/llm_compile_schema"
require "json"

RSpec.describe "Host-compiled math contract artifacts" do # rubocop:disable RSpec/DescribeClass
  def docs_json(name)
    JSON.parse(File.read(File.expand_path("../../docs/#{name}", __dir__)))
  end

  def schema
    docs_json("llm-compile.schema.json")
  end

  def tools
    docs_json("llm-compile-tools.json")
  end

  def vectors
    path = File.expand_path("../fixtures/compile/vectors-v1.json", __dir__)
    JSON.parse(File.read(path))
  end

  def defs
    schema.fetch("$defs")
  end

  def samples
    {
      asciimath: "x^2 + sqrt(y)",
      latex: '\frac{a}{b} + \alpha',
      mathml: '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
              "<mfrac><mi>a</mi><mi>b</mi></mfrac></math>",
      omml: '<m:oMath xmlns:m="http://schemas.openxmlformats.org/' \
            'officeDocument/2006/math"><m:f><m:num><m:r><m:t>a' \
            "</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r>" \
            "</m:den></m:f></m:oMath>",
      unicode: "x^2+1",
      html: "&#x3b1;",
      unitsml: "m*s^-2",
      pma: "ustd(1.230, 0.004)",
      openmath: '<OMOBJ xmlns="http://www.openmath.org/OpenMath" ' \
                'version="2.0"><OMA><OMS cd="arith1" name="plus"/>' \
                "<OMI>1</OMI><OMI>2</OMI></OMA></OMOBJ>",
      content_mathml: '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
                      "<apply><plus/><cn>1</cn><cn>2</cn></apply></math>",
    }
  end

  def collect_refs(node, refs = [])
    case node
    when Hash
      refs << node["$ref"] if node["$ref"].is_a?(String)
      node.each_value { |value| collect_refs(value, refs) }
    when Array
      node.each { |value| collect_refs(value, refs) }
    end
    refs
  end

  it "uses the contract schema id and version" do
    expect(schema.fetch("$schema"))
      .to eq("https://json-schema.org/draft/2020-12/schema")
    expect(schema.fetch("$id")).to eq("urn:plurimath:llm-compile:1")
  end

  it "resolves every $ref inside the schema" do
    refs = collect_refs(schema)
    expect(refs).not_to be_empty
    refs.each do |ref|
      expect(ref).to start_with("#/$defs/")
      expect(defs).to have_key(ref.delete_prefix("#/$defs/"))
    end
  end

  it "lists every input and output notation in VALID_TYPES order" do
    expect(defs.fetch("notation").fetch("enum"))
      .to eq(Plurimath::Math::Compile::INPUT_NOTATIONS)
    expect(defs.fetch("outputNotation").fetch("enum"))
      .to eq(Plurimath::Math::Compile::OUTPUT_NOTATIONS)
    expect(defs.fetch("outputNotation").fetch("enum")).not_to include("pma")
  end

  it "lists the contract error codes" do
    expect(defs.fetch("errorCode").fetch("enum"))
      .to eq(Plurimath::Math::Compile::ERROR_CODES)
  end

  it "matches the closed option sets of the Ruby API" do
    validate_options = defs.fetch("validateOptions")
    compile_options = defs.fetch("compileOptions")
    expect(validate_options.fetch("properties").keys)
      .to eq(Plurimath::Math::Compile::Options::VALIDATE_KEYS.map(&:to_s))
    expect(compile_options.fetch("properties").keys)
      .to eq(Plurimath::Math::Compile::Options::COMPILE_KEYS.map(&:to_s))
    expect(validate_options.fetch("additionalProperties")).to be(false)
    expect(compile_options.fetch("additionalProperties")).to be(false)
    expect(compile_options.dig("properties", "profile", "enum"))
      .to eq(Plurimath::Math::Compile::Options::PROFILES)
    expect(compile_options.dig("properties", "context",
                               "additionalProperties", "enum"))
      .to eq(Plurimath::Math::Compile::Options::CONTEXT_ROLES)
  end

  it "matches the request envelopes of CompilationRequest" do
    expect(defs.fetch("validateRequest").fetch("properties").keys)
      .to eq(%w[schema operation text notation options])
    expect(defs.fetch("validateRequest").fetch("required"))
      .to eq(%w[schema operation text notation])
    expect(defs.fetch("normalizeRequest").fetch("properties").keys)
      .to eq(%w[schema operation text notation options])
    expect(defs.fetch("compileRequest").fetch("properties").keys)
      .to eq(%w[schema operation text from to options])
    expect(defs.fetch("compileRequest").fetch("required"))
      .to eq(%w[schema operation text from to])
    [%w[validateRequest], %w[normalizeRequest], %w[compileRequest]].each do |(name)|
      expect(defs.fetch(name).fetch("additionalProperties")).to be(false)
    end
    expect(defs.dig("request", "oneOf").map { |row| row["$ref"] }).to eq(
      %w[#/$defs/validateRequest #/$defs/normalizeRequest
         #/$defs/compileRequest],
    )
  end

  it "accepts real results from every operation as response documents" do
    samples.each do |notation, text|
      results = [
        Plurimath::Math::Compile.validate(text, notation),
        Plurimath::Math::Compile.normalize(text, notation),
        Plurimath::Math::Compile.compile(text, from: notation, to: :mathml),
      ]
      results.each do |result|
        expect { LlmCompileSchema.validate!(schema, result.to_h) }
          .not_to raise_error
      end
    end

    failures = [
      Plurimath::Math::Compile.validate("α/", :asciimath),
      Plurimath::Math::Compile.validate("x^2 + 1", :asciimath,
                                        options: { max_bytes: 1 }),
      Plurimath::Math::Compile.compile("x", from: :latex, to: :pma),
      Plurimath::Math::Compile.compile("x", from: :nope, to: :mathml),
      Plurimath::Math::Compile.validate("x", :asciimath,
                                        options: { bogus: 1 }),
    ]
    failures.each do |result|
      expect(result).to be_failure
      expect { LlmCompileSchema.validate!(schema, result.to_h) }
        .not_to raise_error
    end
  end

  it "accepts the invalid_request response as a response document" do
    response = JSON.parse(Plurimath::CompilationRequest.call("not json"))
    expect { LlmCompileSchema.validate!(schema, response) }.not_to raise_error
  end

  it "ships self-contained tool definitions for the three operations" do
    loaded = tools
    expect(loaded.fetch("schema")).to eq("plurimath.llm-tools/1")
    expect(loaded.fetch("contract")).to eq(Plurimath::Math::Compile::SCHEMA)
    expect(loaded.fetch("request_schema")).to eq("llm-compile.schema.json")
    names = loaded.fetch("tools").map { |tool| tool.fetch("name") }
    expect(names).to eq(
      %w[plurimath_validate plurimath_normalize plurimath_compile],
    )
    loaded.fetch("tools").each do |tool|
      expect(collect_refs(tool.fetch("input_schema"))).to be_empty,
                                                         "#{tool['name']} has unresolved refs"
    end
  end

  it "matches the tool argument schemas to the contract" do
    by_name = tools.fetch("tools").to_h { |tool| [tool.fetch("name"), tool] }
    validate_schema = by_name.fetch("plurimath_validate").fetch("input_schema")
    normalize_schema = by_name.fetch("plurimath_normalize").fetch("input_schema")
    compile_schema = by_name.fetch("plurimath_compile").fetch("input_schema")

    expect(validate_schema.fetch("properties").keys)
      .to eq(%w[text notation options])
    expect(validate_schema.fetch("required")).to eq(%w[text notation])
    expect(validate_schema.fetch("additionalProperties")).to be(false)
    expect(normalize_schema.fetch("properties").keys)
      .to eq(%w[text notation options])
    expect(normalize_schema.fetch("required")).to eq(%w[text notation])
    expect(compile_schema.fetch("properties").keys)
      .to eq(%w[text from to options])
    expect(compile_schema.fetch("required")).to eq(%w[text from to])
    expect(compile_schema.fetch("additionalProperties")).to be(false)
  end

  it "validates tool-call arguments against the tool input schemas" do
    by_name = tools.fetch("tools").to_h { |tool| [tool.fetch("name"), tool] }
    validate_schema = by_name.fetch("plurimath_validate").fetch("input_schema")
    compile_schema = by_name.fetch("plurimath_compile").fetch("input_schema")

    expect do
      LlmCompileSchema.validate!(validate_schema,
                                 { "text" => "x^2", "notation" => "asciimath",
                                   "options" => { "max_bytes" => 1024 } })
    end.not_to raise_error
    expect do
      LlmCompileSchema.validate!(compile_schema,
                                 { "text" => "\\frac{a}{b}", "from" => "latex",
                                   "to" => "omml",
                                   "options" => { "display_style" => true } })
    end.not_to raise_error

    expect do
      LlmCompileSchema.validate!(validate_schema, { "text" => "x" })
    end.to raise_error(LlmCompileSchema::ValidationError, /notation/)
    expect do
      LlmCompileSchema.validate!(compile_schema,
                                 { "text" => "x", "from" => "latex",
                                   "to" => "pma" })
    end.to raise_error(LlmCompileSchema::ValidationError, /enum/)
    expect do
      LlmCompileSchema.validate!(validate_schema,
                                 { "text" => "x", "notation" => "asciimath",
                                   "options" => { "bogus" => 1 } })
    end.to raise_error(LlmCompileSchema::ValidationError, /unexpected property/)
  end

  it "keeps every conformance vector valid against the schema" do
    loaded = vectors
    expect(loaded.fetch("schema")).to eq("plurimath.compile-vectors/1")
    expect(loaded.fetch("profile")).to eq(Plurimath::Math::Compile::SCHEMA)
    ids = loaded.fetch("cases").map { |row| row.fetch("id") }
    expect(ids.uniq).to eq(ids)

    loaded.fetch("cases").each do |row|
      unless row["schema_valid_request"] == false
        expect { LlmCompileSchema.validate!(schema, row.fetch("request")) }
          .not_to raise_error
      end
      response = JSON.parse(row.fetch("expected_wire"))
      expect { LlmCompileSchema.validate!(schema, response) }
        .not_to raise_error
    end
  end
end
