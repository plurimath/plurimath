# frozen_string_literal: true

require "spec_helper"
require "json"

RSpec.describe Plurimath::CompilationRequest do
  fixture = JSON.parse(
    File.read(File.expand_path("../fixtures/compile/vectors-v1.json", __dir__)),
  )

  # Every key named by +expect+ must match +actual+; nested objects match
  # key by key, so a vector asserts only the portable fields it lists.
  def subset_match?(expect, actual)
    case expect
    when Hash
      expect.all? do |key, value|
        actual.is_a?(Hash) && actual.key?(key) &&
          subset_match?(value, actual[key])
      end
    when Array
      actual.is_a?(Array) && expect.length == actual.length &&
        expect.zip(actual).all? { |e, a| subset_match?(e, a) }
    else
      expect == actual
    end
  end

  fixture.fetch("cases").each do |row|
    it "matches the vector #{row.fetch('id')}" do
      wire = described_class.call(JSON.generate(row.fetch("request")))
      expect(wire).to eq(row.fetch("expected_wire"))
      response = JSON.parse(wire)
      expect(response).to include("schema" => described_class::SCHEMA)
      matched = subset_match?(row.fetch("expect"), response)
      expect(matched).to be(true),
                         "expected #{row.fetch('expect').inspect} to match " \
                         "#{response.inspect}"
    end
  end

  describe "canonical response" do
    let(:json) do
      JSON.generate(
        schema: described_class::SCHEMA,
        operation: "validate",
        text: "x^2 + 1",
        notation: "asciimath",
      )
    end

    it "sorts keys at every level and omits whitespace" do
      wire = described_class.call(json)
      expect(wire).to start_with('{"error":null,"notation":"asciimath",')
      expect(wire).to include('"ok":true,"operation":"validate","output":null,')
      expect(JSON.parse(wire).keys).to eq(
        %w[error notation ok operation output schema stats],
      )
    end

    it "returns the same bytes for the same request" do
      first = described_class.call(json)
      second = described_class.call(json)
      expect(second).to eq(first)
    end

    it "matches the Result of the underlying Compile call" do
      result = Plurimath::Math::Compile.validate("x^2 + 1", :asciimath)
      expect(JSON.parse(described_class.call(json))).to eq(result.to_h)
    end

    it "forwards the operation and options to Compile" do
      request = JSON.generate(
        "schema" => described_class::SCHEMA,
        "operation" => "compile",
        "text" => "\\dfrac{1}{2}",
        "from" => "latex",
        "to" => "asciimath",
        "options" => { "max_bytes" => 1024 },
      )
      response = JSON.parse(described_class.call(request))
      expect(response).to include(
        "ok" => true,
        "operation" => "compile",
        "notation" => "asciimath",
        "output" => "frac(1)(2)",
      )
    end

    it "reports a limit refusal through Compile options" do
      request = JSON.generate(
        schema: described_class::SCHEMA,
        operation: "validate",
        text: "x^2 + 1",
        notation: "asciimath",
        options: { max_bytes: 3 },
      )
      response = JSON.parse(described_class.call(request))
      expect(response).to include("ok" => false)
      expect(response.fetch("error")).to include(
        "code" => "input_too_large",
        "byte_offset" => nil,
        "char_offset" => nil,
      )
    end

    it "reports a parse refusal with the ParseError diagnostics" do
      request = JSON.generate(
        schema: described_class::SCHEMA,
        operation: "validate",
        text: "α/",
        notation: "asciimath",
      )
      response = JSON.parse(described_class.call(request))
      expect(response).to include(
        "ok" => false,
        "notation" => "asciimath",
        "output" => nil,
        "stats" => nil,
      )
      expect(response.fetch("error")).to include(
        "code" => "parse_error",
        "byte_offset" => 2,
        "char_offset" => 1,
        "category" => nil,
        "cause" => "Parslet::ParseFailed",
      )
    end
  end

  describe "malformed requests" do
    invalid_requests = {
      "not JSON" => "not json",
      "a JSON array" => "[]",
      "a JSON string" => '"x"',
      "a non-string argument" => nil,
      "a wrong schema" => JSON.generate(schema: "other", operation: "validate",
                                        text: "x", notation: "asciimath"),
      "a missing schema" => JSON.generate(operation: "validate", text: "x",
                                          notation: "asciimath"),
      "an unknown operation" => JSON.generate(
        schema: "plurimath.compile/1", operation: "bogus",
        text: "x", notation: "asciimath"
      ),
      "a missing text" => JSON.generate(
        schema: "plurimath.compile/1", operation: "validate",
        notation: "asciimath"
      ),
      "a missing notation" => JSON.generate(schema: "plurimath.compile/1",
                                            operation: "normalize",
                                            text: "x"),
      "a missing from" => JSON.generate(
        schema: "plurimath.compile/1", operation: "compile", text: "x",
        to: "mathml"
      ),
      "a missing to" => JSON.generate(
        schema: "plurimath.compile/1", operation: "compile", text: "x",
        from: "latex"
      ),
      "an unknown field" => JSON.generate(
        schema: "plurimath.compile/1", operation: "validate", text: "x",
        notation: "asciimath", extra: 1
      ),
      "a compile field on validate" => JSON.generate(
        schema: "plurimath.compile/1", operation: "validate", text: "x",
        notation: "asciimath", to: "mathml"
      ),
    }

    invalid_requests.each do |label, request|
      it "reports #{label} as invalid_request without raising" do
        wire = described_class.call(request)
        response = JSON.parse(wire)
        expect(response).to eq(
          "schema" => described_class::SCHEMA,
          "operation" => nil,
          "ok" => false,
          "notation" => nil,
          "output" => nil,
          "stats" => nil,
          "error" => {
            "code" => "invalid_request",
            "message" => response.dig("error", "message"),
            "byte_offset" => nil,
            "char_offset" => nil,
            "category" => nil,
            "cause" => nil,
          },
        )
        expect(response.dig("error", "message")).to be_a(String)
        expect(response.dig("error", "message")).not_to be_empty
        expect(response.fetch("error").keys).to eq(
          %w[byte_offset category cause char_offset code message],
        )
        expect(wire).to eq(described_class.call(request))
      end
    end

    it "rejects a non-object JSON value such as null" do
      response = JSON.parse(described_class.call("null"))
      expect(response).to include("ok" => false)
      expect(response.dig("error", "code")).to eq("invalid_request")
    end
  end
end
