# frozen_string_literal: true

require "spec_helper"
require "plurimath/evaluation_request"

RSpec.describe Plurimath::EvaluationRequest do
  def call(request)
    JSON.parse(Plurimath::EvaluationRequest.call(JSON.generate(request)))
  end

  def series_request(operation, extra = {})
    {
      "schema" => Plurimath::EvaluationRequest::SERIES_SCHEMA,
      "operation" => operation,
      "series" => {
        "unit" => "V",
        "values" => %w[9.8 10.0 10.2],
        "axis" => %w[t0 t1 t2],
      },
    }.merge(extra)
  end

  it "replays the mean with the series unit and exact rational text" do
    response = call(
      "schema" => Plurimath::EvaluationRequest::SERIES_SCHEMA,
      "operation" => "mean_of",
      "series" => { "unit" => "V", "values" => %w[1 2 4] },
    )
    expect(response["ok"]).to be(true)
    expect(response["engine"]).to eq("plurimath.series/1")
    expect(response["result"]["operation"]).to eq("mean_of")
    expect(response["result"]["value"]["magnitude"]).to eq("7/3")
    expect(response["result"]["value"]["unit"]).to eq("V")
  end

  it "counts, minimises and maximises" do
    expect(call(series_request("count_of"))["result"])
      .to eq("operation" => "count_of", "count" => "3")
    expect(call(series_request("min_of"))["result"]["value"]["magnitude"])
      .to eq("9.8")
    expect(call(series_request("max_of"))["result"]["value"]["magnitude"])
      .to eq("10.2")
  end

  it "reports the n-1 standard deviation at the guard digits" do
    response = call(
      "schema" => Plurimath::EvaluationRequest::SERIES_SCHEMA,
      "operation" => "stddev_of",
      "series" => { "unit" => "V", "values" => %w[1 2 4] },
      "guard_digits" => 12,
    )
    result = response["result"]
    expect(result["sample_variance"]).to eq("7/3")
    expect(result["degrees_of_freedom"]).to eq("2")
    expect(result["standard_deviation"]).to eq("1.52752523165")
    expect(result["standard_deviation_exact"]).to be(false)
    expect(result["value"]["magnitude"]).to eq("1.52752523165")
  end

  it "reports the type A uncertainty as a PM 1002 standard node" do
    response = call(series_request("type_a", "guard_digits" => 12))
    result = response["result"]
    expect(result["mean"]["magnitude"]).to eq("10")
    expect(result["sample_variance"]).to eq("0.04")
    expect(result["variance_of_mean"]).to eq("1/75")
    expect(result["standard_deviation"]).to eq("0.2")
    expect(result["standard_deviation_exact"]).to be(true)
    expect(result["standard_uncertainty"]).to eq("0.115470053838")
    expect(result["standard_uncertainty_exact"]).to be(false)
    expect(result["uncertainty"]).to eq(
      "category" => "standard",
      "value" => "10",
      "magnitude" => "0.115470053838",
      "unit" => "V",
    )
  end

  it "indexes by axis label" do
    response = call(series_request("at", "index" => "t1"))
    expect(response["result"]["position"]).to eq("1")
    expect(response["result"]["axis_value"]).to eq("t1")
    expect(response["result"]["value"]["magnitude"]).to eq("10")
  end

  it "propagates the type A uncertainty with the default k = 2 recorded" do
    response = call(
      series_request(
        "propagate",
        "expression" => {
          "type" => "binary", "operator" => "^",
          "left" => { "type" => "variable", "name" => "x" },
          "right" => { "type" => "number", "text" => "2" }
        },
        "variable" => "x",
        "guard_digits" => 12,
      ),
    )
    result = response["result"]
    expect(result["estimate"]).to eq("100")
    expect(result["variance"]).to eq("16/3")
    expect(result["standard_uncertainty"]).to eq("2.30940107676")
    expect(result["degrees_of_freedom"]).to eq(
      "effective" => "2", "status" => "finite",
    )
    expect(result["coverage_factor"]).to eq("2")
    expect(result["coverage_factor_source"]).to eq("default")
    expect(result["coverage_probability"]).to be_nil
    expect(result["expanded_uncertainty"]).to eq("4.61880215352")
    expect(result["adequacy"]).to eq("not_assessed")
    expect(result["type_a"]["standard_uncertainty"]).to eq("0.115470053838")
  end

  it "takes the coverage factor from a stated probability" do
    response = call(
      series_request(
        "propagate",
        "expression" => {
          "type" => "binary", "operator" => "^",
          "left" => { "type" => "variable", "name" => "x" },
          "right" => { "type" => "number", "text" => "2" }
        },
        "guard_digits" => 8,
        "probability" => "0.95",
      ),
    )
    result = response["result"]
    expect(result["coverage_factor"]).to eq("4.3026527")
    expect(result["coverage_factor_source"]).to eq("probability")
    expect(result["coverage_probability"]).to eq("0.95")
  end

  it "refuses a statistic of a one-element series" do
    response = call(
      "schema" => Plurimath::EvaluationRequest::SERIES_SCHEMA,
      "operation" => "type_a",
      "series" => { "unit" => "V", "values" => %w[1] },
    )
    expect(response["ok"]).to be(false)
    expect(response["error"]["code"]).to eq("UnsupportedExpressionError")
  end

  it "refuses malformed requests" do
    expect(call("schema" => Plurimath::EvaluationRequest::SERIES_SCHEMA,
                "operation" => "bogus",
                "series" => { "unit" => "V", "values" => %w[1] })["error"]["code"])
      .to eq("InvalidRequest")
    expect(call(series_request("at"))["error"]["code"]).to eq("InvalidRequest")
    expect(call(series_request("at", "index" => "absent"))["error"]["code"])
      .to eq("InvalidRequest")
    expect(call(series_request("mean_of", "guard_digits" => 0))["error"]["code"])
      .to eq("InvalidRequest")
  end
end
