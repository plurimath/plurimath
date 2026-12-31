# frozen_string_literal: true

require "spec_helper"
require "plurimath/evaluation_request"

RSpec.describe Plurimath::EvaluationRequest do
  def request(overrides = {})
    {
      "schema" => Plurimath::EvaluationRequest::CONSTRAINT_SCHEMA,
      "limit" => { "value" => "100.0", "unit" => "V", "operator" => "<=" },
      "result" => { "value" => "99.7", "unit" => "V" },
      "rule" => { "kind" => "simple" },
    }.merge(overrides)
  end

  def call(overrides = {})
    JSON.parse(described_class.call(JSON.generate(request(overrides))))
  end

  it "decides a simple acceptance with the signed residual" do
    response = call
    expect(response["ok"]).to be(true)
    expect(response["engine"]).to eq("plurimath.constraint/1")
    result = response["result"]
    expect(result["applicability"]).to eq("applicable")
    expect(result["verdict"]).to eq("satisfied")
    expect(result["rule"]).to eq("kind" => "simple")
    expect(result["residual"]["magnitude"]).to eq("-0.3")
    expect(result["residual"]["unit"]).to eq("V")
    expect(result["residual_accuracy"]).to eq("limited")
    expect(result).not_to have_key("expanded_uncertainty")
    expect(result).not_to have_key("guard_band")
    expect(result).not_to have_key("zone")
  end

  it "decides the boundary exactly" do
    response = call(
      "result" => { "value" => "100.0", "unit" => "V" },
    )
    expect(response["result"]["verdict"]).to eq("satisfied")
    expect(response["result"]["residual"]["magnitude"]).to eq("0.0")
  end

  it "decides a lower limit with a positive residual" do
    response = call(
      "limit" => { "value" => "10.00", "unit" => "kOhm", "operator" => ">=" },
      "result" => { "value" => "10.02", "unit" => "kOhm" },
    )
    expect(response["result"]["verdict"]).to eq("satisfied")
    expect(response["result"]["residual"]["magnitude"]).to eq("0.02")
    expect(response["result"]["residual"]["unit"]).to eq("kOhm")
  end

  it "decides the guarded conditional zone of PM 1012 clause 6.2" do
    response = call(
      "result" => {
        "value" => "99.7", "unit" => "V",
        "uncertainty" => { "category" => "expanded", "magnitude" => "0.5" }
      },
      "rule" => { "kind" => "guarded", "k" => "2" },
    )
    result = response["result"]
    expect(result["verdict"]).to eq("conditional")
    expect(result["residual"]["magnitude"]).to eq("-0.3")
    expect(result["expanded_uncertainty"]).to eq("0.5")
    expect(result["guard_band"]).to eq("1.0")
    expect(result["zone"]).to eq("lower" => "99.0", "upper" => "100.0")
    expect(result["rule"]).to eq("kind" => "guarded", "k" => "2")
  end

  it "decides the band edge as conditional" do
    response = call(
      "result" => {
        "value" => "99.0", "unit" => "V",
        "uncertainty" => { "category" => "expanded", "magnitude" => "0.5" }
      },
      "rule" => { "kind" => "guarded", "k" => "2" },
    )
    expect(response["result"]["verdict"]).to eq("conditional")
    expect(response["result"]["residual"]["magnitude"]).to eq("-1.0")
  end

  it "expands a standard uncertainty by the coverage factor" do
    response = call(
      "result" => {
        "value" => "99.7", "unit" => "V",
        "uncertainty" => { "category" => "standard", "magnitude" => "0.5" }
      },
      "rule" => { "kind" => "guarded", "k" => 2 },
    )
    result = response["result"]
    expect(result["verdict"]).to eq("conditional")
    expect(result["expanded_uncertainty"]).to eq("1.0")
    expect(result["guard_band"]).to eq("2.0")
    expect(result["zone"]).to eq("lower" => "98.0", "upper" => "100.0")
    expect(result["rule"]).to eq("kind" => "guarded", "k" => "2")
  end

  it "converts a result stated in another scale of the limit's dimension" do
    response = call(
      "result" => { "value" => "99700", "unit" => "mV" },
    )
    expect(response["result"]["verdict"]).to eq("satisfied")
    expect(response["result"]["residual"]["magnitude"]).to eq("-0.3")
  end

  it "records the R 134 applicability guard" do
    guard = { "name" => "regime", "equals" => "R 134" }
    applicable = call(
      "result" => { "value" => "99.7", "unit" => "V" },
      "guard" => guard,
      "scope" => { "regime" => "R 134" },
    )
    expect(applicable["result"]["applicability"]).to eq("applicable")
    expect(applicable["result"]["verdict"]).to eq("satisfied")
    inapplicable = call(
      "result" => { "value" => "99.7", "unit" => "V" },
      "guard" => guard,
      "scope" => { "regime" => "R 60" },
    )
    expect(inapplicable["result"]["applicability"]).to eq("inapplicable")
    expect(inapplicable["result"]["verdict"]).to eq("inapplicable")
    expect(inapplicable["result"]).not_to have_key("residual")
  end

  it "evaluates an expression guard through the evaluator path" do
    response = call(
      "result" => { "value" => "99.7", "unit" => "V" },
      "guard" => { "expression" => "x <= 5", "bindings" => { "x" => "3" } },
    )
    expect(response["result"]["applicability"]).to eq("applicable")
  end

  it "refuses dimensionally incoherent operands with DimensionMismatch" do
    response = call(
      "result" => { "value" => "10.0", "unit" => "s" },
    )
    expect(response["ok"]).to be(false)
    expect(response["error"]["code"]).to eq("DimensionMismatch")
    expect(response["error"]["expected"]).to be_a(Hash)
    expect(response["error"]["got"]).to be_a(Hash)
  end

  it "refuses guarded acceptance without an uncertainty" do
    response = call(
      "result" => { "value" => "99.7", "unit" => "V" },
      "rule" => { "kind" => "guarded", "k" => "2" },
    )
    expect(response["ok"]).to be(false)
    expect(response["error"]["code"]).to eq("InvalidRequest")
  end

  it "refuses a non-boolean applicability guard" do
    response = call(
      "result" => { "value" => "99.7", "unit" => "V" },
      "guard" => { "expression" => "1 + 2" },
    )
    expect(response["ok"]).to be(false)
    expect(response["error"]["code"]).to eq("UnsupportedExpressionError")
  end

  it "does not depend on JSON key order" do
    first = JSON.generate(request)
    second = JSON.generate(
      "rule" => { "kind" => "simple" },
      "result" => { "unit" => "V", "value" => "99.7" },
      "limit" => { "operator" => "<=", "unit" => "V", "value" => "100.0" },
      "schema" => Plurimath::EvaluationRequest::CONSTRAINT_SCHEMA,
    )
    expect(described_class.call(second))
      .to eq(described_class.call(first))
  end
end
