# frozen_string_literal: true

require "spec_helper"
require "bigdecimal"
require "unitsml"

RSpec.describe Plurimath::Math::Evaluation::Constraint do
  def amount(text, unit)
    described_class::Amount.from_text(text, Unitsml.parse(unit))
  end

  def evaluate(**overrides)
    args = {
      limit: "100.0",
      operator: "<=",
      result: "99.7",
      unit: "V",
      rule: { kind: :simple },
      uncertainty: nil,
      guard: nil,
      scope: nil,
    }.merge(overrides)
    result_unit = args.delete(:result_unit) || args[:unit]
    described_class.evaluate(
      limit: amount(args[:limit], args[:unit]),
      operator: args[:operator],
      result: amount(args[:result], result_unit),
      rule: args[:rule],
      uncertainty: args[:uncertainty],
      guard: args[:guard],
      scope: args[:scope],
    )
  end

  describe "simple acceptance" do
    it "decides an upper limit with the signed residual" do
      outcome = evaluate
      expect(outcome.verdict).to eq(:satisfied)
      expect(outcome.applicability).to eq(:applicable)
      expect(outcome.residual).to eq(-3r / 10)
      expect(outcome.residual_text).to eq("-0.3")
      expect(outcome.exact?).to be(false)
      expect(outcome.rule.simple?).to be(true)
    end

    it "decides a boundary-exact upper limit as satisfied" do
      outcome = evaluate(result: "100.0")
      expect(outcome.verdict).to eq(:satisfied)
      expect(outcome.residual).to eq(0)
      expect(outcome.residual_text).to eq("0.0")
    end

    it "decides an upper limit over the boundary as not-satisfied" do
      outcome = evaluate(result: "100.1")
      expect(outcome.verdict).to eq(:not_satisfied)
      expect(outcome.residual_text).to eq("0.1")
    end

    it "decides a lower limit with a positive residual (PM 1012 clause 7)" do
      outcome = evaluate(limit: "10.00", result: "10.02", operator: ">=",
                         unit: "kOhm")
      expect(outcome.verdict).to eq(:satisfied)
      expect(outcome.residual).to eq(1r / 50)
      expect(outcome.residual_text).to eq("0.02")
    end

    it "decides a lower limit under the boundary as not-satisfied" do
      outcome = evaluate(limit: "10.00", result: "9.99", operator: ">=",
                         unit: "kOhm")
      expect(outcome.verdict).to eq(:not_satisfied)
      expect(outcome.residual_text).to eq("-0.01")
    end

    it "keeps exact integer operands exact" do
      outcome = evaluate(limit: "100", result: "99")
      expect(outcome.verdict).to eq(:satisfied)
      expect(outcome.residual_text).to eq("-1")
      expect(outcome.exact?).to be(true)
    end

    it "rounds the residual to the coarser declared decimal place" do
      outcome = evaluate(limit: "100.0", result: "99.75")
      expect(outcome.residual).to eq(-3r / 10)
      expect(outcome.residual_text).to eq("-0.3")
      expect(outcome.exact?).to be(false)
    end

    it "converts the result into the limit's unit before comparing" do
      outcome = evaluate(result: "99700", result_unit: "mV")
      expect(outcome.verdict).to eq(:satisfied)
      expect(outcome.residual_text).to eq("-0.3")
      expect(outcome.residual_formula.norm_text).to eq("V")
    end

    it "refuses dimensionally incoherent operands with DimensionMismatch" do
      error = begin
        evaluate(result: "10.0", result_unit: "s")
      rescue Plurimath::Errors::Evaluation::DimensionMismatch => e
        e
      end
      expect(error).to be_a(Plurimath::Errors::Evaluation::DimensionMismatch)
      expect(error.expected).to eq(amount("100.0", "V").quantity.dimension_vector)
      expect(error.got).to eq(amount("10.0", "s").quantity.dimension_vector)
    end
  end

  describe "guarded acceptance" do
    let(:uncertainty) do
      { category: :expanded, magnitude: amount("0.5", "V") }
    end

    it "decides the conditional zone of PM 1012 clause 6.2" do
      outcome = evaluate(rule: { kind: :guarded, k: 2 },
                         uncertainty: uncertainty)
      expect(outcome.verdict).to eq(:conditional)
      expect(outcome.residual_text).to eq("-0.3")
      expect(outcome.expanded_uncertainty_text).to eq("0.5")
      expect(outcome.guard_band_text).to eq("1.0")
      expect(outcome.zone_text).to eq(%w[99.0 100.0])
    end

    it "treats the band edge as conditional" do
      outcome = evaluate(result: "99.0", rule: { kind: :guarded, k: 2 },
                         uncertainty: uncertainty)
      expect(outcome.verdict).to eq(:conditional)
      expect(outcome.residual_text).to eq("-1.0")
    end

    it "decides below the band as satisfied and over the limit as not-satisfied" do
      below = evaluate(result: "98.9", rule: { kind: :guarded, k: 2 },
                       uncertainty: uncertainty)
      expect(below.verdict).to eq(:satisfied)
      expect(below.residual_text).to eq("-1.1")
      above = evaluate(result: "100.2", rule: { kind: :guarded, k: 2 },
                       uncertainty: uncertainty)
      expect(above.verdict).to eq(:not_satisfied)
      expect(above.residual_text).to eq("0.2")
    end

    it "mirrors the conditional zone for a lower limit" do
      outcome = evaluate(limit: "10.00", result: "10.05", operator: ">=",
                         unit: "kOhm", rule: { kind: :guarded, k: 2 },
                         uncertainty: { category: :expanded,
                                        magnitude: amount("0.05", "kOhm") })
      expect(outcome.verdict).to eq(:conditional)
      expect(outcome.residual_text).to eq("0.05")
      expect(outcome.guard_band_text).to eq("0.10")
      expect(outcome.zone_text).to eq(%w[10.00 10.10])
      satisfied = evaluate(limit: "10.00", result: "10.11", operator: ">=",
                           unit: "kOhm", rule: { kind: :guarded, k: 2 },
                           uncertainty: { category: :expanded,
                                          magnitude: amount("0.05", "kOhm") })
      expect(satisfied.verdict).to eq(:satisfied)
      not_satisfied = evaluate(limit: "10.00", result: "9.99",
                               operator: ">=", unit: "kOhm",
                               rule: { kind: :guarded, k: 2 },
                               uncertainty: { category: :expanded,
                                              magnitude: amount("0.05", "kOhm") })
      expect(not_satisfied.verdict).to eq(:not_satisfied)
    end

    it "expands a standard uncertainty by the coverage factor" do
      outcome = evaluate(rule: { kind: :guarded, k: 2 },
                         uncertainty: { category: :standard,
                                        magnitude: amount("0.5", "V") })
      expect(outcome.verdict).to eq(:conditional)
      expect(outcome.expanded_uncertainty_text).to eq("1.0")
      expect(outcome.guard_band_text).to eq("2.0")
      expect(outcome.zone_text).to eq(%w[98.0 100.0])
    end

    it "requires a result uncertainty under guarded acceptance" do
      expect do
        evaluate(rule: { kind: :guarded, k: 2 })
      end.to raise_error(described_class::InvalidInput, /uncertainty/)
    end
  end

  describe "decision rules" do
    it "rejects unknown kinds, nonpositive k and k on simple acceptance" do
      expect { evaluate(rule: { kind: :bogus }) }.to raise_error(described_class::InvalidInput)
      expect do
        evaluate(rule: { kind: :guarded, k: 0 },
                 uncertainty: { category: :expanded,
                                magnitude: amount("0.5", "V") })
      end.to raise_error(described_class::InvalidInput)
      expect do
        evaluate(rule: { kind: :simple, k: 2 })
      end.to raise_error(described_class::InvalidInput)
    end
  end

  describe "applicability guards" do
    it "evaluates the R 134 name guard against the scope" do
      guard = { name: "regime", equals: "R 134" }
      applicable = evaluate(guard: guard, scope: { "regime" => "R 134" })
      expect(applicable.applicability).to eq(:applicable)
      expect(applicable.verdict).to eq(:satisfied)
      inapplicable = evaluate(guard: guard, scope: { "regime" => "R 60" })
      expect(inapplicable.verdict).to eq(:inapplicable)
      expect(inapplicable.applicability).to eq(:inapplicable)
      expect(inapplicable.residual).to be_nil
    end

    it "records the inapplicable verdict without requiring a guarded uncertainty" do
      outcome = evaluate(rule: { kind: :guarded, k: 2 },
                         guard: { name: "regime", equals: "R 134" },
                         scope: { "regime" => "R 60" })
      expect(outcome.verdict).to eq(:inapplicable)
      expect(outcome.rule.guarded?).to be(true)
    end

    it "evaluates a boolean expression guard through the evaluator" do
      formula = Plurimath::Math.parse("x <= 5", :asciimath)
      expect(evaluate(guard: formula, scope: { "x" => 3 }).applicability)
        .to eq(:applicable)
      expect(evaluate(guard: formula, scope: { "x" => 7 }).applicability)
        .to eq(:inapplicable)
      hash_guard = { expression: "x <= 5", bindings: { "x" => "3" } }
      expect(evaluate(guard: hash_guard).applicability).to eq(:applicable)
    end

    it "refuses a non-boolean guard and a missing scope name" do
      expect do
        evaluate(guard: Plurimath::Math.parse("1 + 2", :asciimath))
      end.to raise_error(Plurimath::Errors::Evaluation::UnsupportedExpressionError)
      expect do
        evaluate(guard: { name: "regime", equals: "R 134" }, scope: {})
      end.to raise_error(Plurimath::Errors::Evaluation::MissingVariableError)
    end
  end
end
