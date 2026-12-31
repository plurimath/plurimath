# frozen_string_literal: true

# Regenerates the PM 1011 / PM 1012 evaluation corpus generations in
# spec/fixtures/evaluation. Run from the repository root:
#
#   bundle exec ruby -Ilib spec/support/generate_pm_corpus.rb
#
# Each generation seals its cases with the SHA-256 of the canonical JSON the
# evaluation request wire uses; spec/plurimath/evaluation_pm_corpus_spec.rb
# verifies the seal before replaying the expected wires.

require "digest"
require "json"
require "plurimath/evaluation_request"

X_SQUARED = {
  "type" => "binary", "operator" => "^",
  "left" => { "type" => "variable", "name" => "x" },
  "right" => { "type" => "number", "text" => "2" }
}.freeze

VOLTAGE = %w[9.8 10.0 10.2].freeze
AXIS = %w[t0 t1 t2].freeze

def limit(value, unit, operator = "<=")
  { "value" => value, "unit" => unit, "operator" => operator }
end

def result(value, unit, uncertainty = nil)
  { "value" => value, "unit" => unit }.tap do |hash|
    hash["uncertainty"] = uncertainty if uncertainty
  end
end

def expanded(magnitude)
  { "category" => "expanded", "magnitude" => magnitude }
end

def standard(magnitude)
  { "category" => "standard", "magnitude" => magnitude }
end

SIMPLE_RULE = { "kind" => "simple" }.freeze
GUARDED_RULE = { "kind" => "guarded", "k" => "2" }.freeze

SERIES_REQUESTS = [
  ["count-of-voltage-series",
   { "operation" => "count_of",
     "series" => { "unit" => "V", "values" => VOLTAGE, "axis" => AXIS } }],
  ["min-of-voltage-series",
   { "operation" => "min_of",
     "series" => { "unit" => "V", "values" => VOLTAGE, "axis" => AXIS } }],
  ["max-of-voltage-series",
   { "operation" => "max_of",
     "series" => { "unit" => "V", "values" => VOLTAGE, "axis" => AXIS } }],
  ["mean-of-voltage-series",
   { "operation" => "mean_of",
     "series" => { "unit" => "V", "values" => VOLTAGE, "axis" => AXIS } }],
  ["mean-of-exact-rational",
   { "operation" => "mean_of",
     "series" => { "unit" => "V", "values" => %w[1 2 4] } }],
  ["mean-of-kilo-unit",
   { "operation" => "mean_of",
     "series" => { "unit" => "kV", "values" => %w[1 2] } }],
  ["stddev-of-exact",
   { "operation" => "stddev_of", "guard_digits" => 12,
     "series" => { "unit" => "V", "values" => %w[1 2 3] } }],
  ["stddev-of-irrational",
   { "operation" => "stddev_of", "guard_digits" => 12,
     "series" => { "unit" => "V", "values" => %w[1 2 4] } }],
  ["at-axis-label",
   { "operation" => "at", "index" => "t1",
     "series" => { "unit" => "V", "values" => VOLTAGE, "axis" => AXIS } }],
  ["at-position",
   { "operation" => "at", "index" => 1,
     "series" => { "unit" => "V", "values" => %w[1 2 4] } }],
  ["type-a-voltage-series",
   { "operation" => "type_a", "guard_digits" => 12,
     "series" => { "unit" => "V", "values" => VOLTAGE } }],
  ["type-a-exact-mean-uncertainty",
   { "operation" => "type_a", "guard_digits" => 12,
     "series" => { "unit" => "V", "values" => %w[10 12] } }],
  ["type-a-insufficient-series",
   { "operation" => "type_a",
     "series" => { "unit" => "V", "values" => %w[1] } }],
  ["type-a-loop-propagate-default-k",
   { "operation" => "propagate", "variable" => "x", "guard_digits" => 12,
     "series" => { "unit" => "V", "values" => VOLTAGE },
     "expression" => X_SQUARED }],
  ["type-a-loop-propagate-probability",
   { "operation" => "propagate", "variable" => "x", "guard_digits" => 8,
     "probability" => "0.95",
     "series" => { "unit" => "V", "values" => VOLTAGE },
     "expression" => X_SQUARED }],
  ["at-out-of-range",
   { "operation" => "at", "index" => "5",
     "series" => { "unit" => "V", "values" => %w[1 2] } }],
].freeze

CONSTRAINT_REQUESTS = [
  ["r60-simple-satisfied-upper",
   { "limit" => limit("100.0", "V"), "result" => result("99.7", "V"),
     "rule" => SIMPLE_RULE }],
  ["r60-simple-boundary-upper",
   { "limit" => limit("100.0", "V"), "result" => result("100.0", "V"),
     "rule" => SIMPLE_RULE }],
  ["r60-simple-not-satisfied-upper",
   { "limit" => limit("100.0", "V"), "result" => result("100.1", "V"),
     "rule" => SIMPLE_RULE }],
  ["r60-simple-satisfied-lower",
   { "limit" => limit("10.00", "kOhm", ">="),
     "result" => result("10.02", "kOhm"), "rule" => SIMPLE_RULE }],
  ["r60-simple-boundary-lower-exact",
   { "limit" => limit("10", "kOhm", ">="), "result" => result("10", "kOhm"),
     "rule" => SIMPLE_RULE }],
  ["r60-simple-not-satisfied-lower",
   { "limit" => limit("10.00", "kOhm", ">="),
     "result" => result("9.99", "kOhm"), "rule" => SIMPLE_RULE }],
  ["r60-guarded-conditional",
   { "limit" => limit("100.0", "V"),
     "result" => result("99.7", "V", expanded("0.5")),
     "rule" => GUARDED_RULE }],
  ["r60-guarded-edge-conditional",
   { "limit" => limit("100.0", "V"),
     "result" => result("99.0", "V", expanded("0.5")),
     "rule" => GUARDED_RULE }],
  ["r60-guarded-satisfied",
   { "limit" => limit("100.0", "V"),
     "result" => result("98.9", "V", expanded("0.5")),
     "rule" => GUARDED_RULE }],
  ["r60-guarded-not-satisfied",
   { "limit" => limit("100.0", "V"),
     "result" => result("100.2", "V", expanded("0.5")),
     "rule" => GUARDED_RULE }],
  ["r60-guarded-lower-conditional",
   { "limit" => limit("10.00", "kOhm", ">="),
     "result" => result("10.05", "kOhm", expanded("0.05")),
     "rule" => GUARDED_RULE }],
  ["r60-guarded-standard-uncertainty",
   { "limit" => limit("100.0", "V"),
     "result" => result("99.7", "V", standard("0.5")),
     "rule" => GUARDED_RULE }],
  ["r60-result-in-millivolts",
   { "limit" => limit("100.0", "V"), "result" => result("99700", "mV"),
     "rule" => SIMPLE_RULE }],
  ["r134-guard-applicable",
   { "limit" => limit("100.0", "V"), "result" => result("99.7", "V"),
     "rule" => SIMPLE_RULE,
     "guard" => { "name" => "regime", "equals" => "R 134" },
     "scope" => { "regime" => "R 134" } }],
  ["r134-guard-inapplicable",
   { "limit" => limit("100.0", "V"), "result" => result("99.7", "V"),
     "rule" => SIMPLE_RULE,
     "guard" => { "name" => "regime", "equals" => "R 134" },
     "scope" => { "regime" => "R 60" } }],
  ["r134-guard-expression",
   { "limit" => limit("100.0", "V"), "result" => result("99.7", "V"),
     "rule" => SIMPLE_RULE,
     "guard" => { "expression" => "x <= 5",
                  "bindings" => { "x" => "3" } } }],
  ["constraint-dimension-mismatch",
   { "limit" => limit("100.0", "V"), "result" => result("10.0", "s"),
     "rule" => SIMPLE_RULE }],
  ["constraint-guarded-requires-uncertainty",
   { "limit" => limit("100.0", "V"), "result" => result("99.7", "V"),
     "rule" => GUARDED_RULE }],
  ["constraint-guard-non-boolean",
   { "limit" => limit("100.0", "V"), "result" => result("99.7", "V"),
     "rule" => SIMPLE_RULE,
     "guard" => { "expression" => "1 + 2" } }],
  ["constraint-guard-missing-name",
   { "limit" => limit("100.0", "V"), "result" => result("99.7", "V"),
     "rule" => SIMPLE_RULE,
     "guard" => { "name" => "regime", "equals" => "R 134" },
     "scope" => {} }],
].freeze

def write_generation(name, schema, profile, register, requests)
  cases = requests.map do |id, request|
    full = { "schema" => schema }.merge(request)
    wire = Plurimath::EvaluationRequest.call(JSON.generate(full))
    { "id" => id, "request" => full, "expected_wire" => wire }
  end
  digest = Digest::SHA256.hexdigest(Plurimath::EvaluationRequest.canonical(cases))
  payload = {
    "schema" => "plurimath.evaluation-generation/1",
    "generation" => name,
    "profile" => profile,
    "register" => register,
    "seal" => { "cases" => cases.length, "cases_sha256" => "sha256:#{digest}" },
    "cases" => cases,
  }
  path = File.expand_path("../fixtures/evaluation/#{name}.json", __dir__)
  File.write(path, "#{JSON.pretty_generate(payload)}\n")
end

write_generation(
  "pm-1011-series-v1",
  Plurimath::EvaluationRequest::SERIES_SCHEMA,
  "plurimath.evaluate.series/1",
  ["PM 1011:2026(E) clause 8", "PM 1011:2026(E) clause 6.3",
   "PM 1009:2026(E) clause 7", "PM 1002:2026(E) clause 5"],
  SERIES_REQUESTS,
)

write_generation(
  "pm-1012-constraints-v1",
  Plurimath::EvaluationRequest::CONSTRAINT_SCHEMA,
  "plurimath.evaluate.constraint/1",
  ["PM 1012:2026(E) clauses 5-8", "PM 1011:2026(E) clause 6.3"],
  CONSTRAINT_REQUESTS,
)
