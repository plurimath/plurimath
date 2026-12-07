require "spec_helper"

RSpec.describe Plurimath::Math::Evaluation::Evaluator do
  let(:formula) do
    Plurimath::Math::Formula.new([
      Plurimath::Math::Function::Sqrt.new(Plurimath::Math::Number.new("2"))
    ])
  end

  it "uses the explicit deferred representation without rendering the formula" do
    ast = { "type" => "sqrt", "argument" => { "type" => "number", "value" => "2" } }
    expect(formula).not_to receive(:to_asciimath)
    result = described_class.new(formula, {}, mode: :strict, unevaluated: [ast]).evaluate
    expect(result.value).to be_nil
    expect(result.unevaluated).to eq([ast])
  end

  it "preserves the legacy rendered representation by default" do
    expect(formula).to receive(:to_asciimath).and_return("sqrt(2)")
    expect(described_class.new(formula, {}, mode: :strict).evaluate.unevaluated).to eq(["sqrt(2)"])
  end

  it "requires an array or nil and accepts an explicit empty representation" do
    expect { described_class.new(formula, {}, unevaluated: {}) }.to raise_error(ArgumentError)
    expect(formula).not_to receive(:to_asciimath)
    expect(described_class.new(formula, {}, mode: :strict, unevaluated: []).evaluate.unevaluated).to eq([])
  end

  describe "the strict-mode residual tree" do
    def residual(source, bindings = {})
      Plurimath::Math.parse(source, :asciimath).evaluate(bindings, mode: :strict)
    end

    it "folds every clean operand span and keeps the deferred subtrees symbolic" do
      outcome = residual("sin(x) + 2*3", { x: Rational(1, 3) })

      expect(outcome.residual_tree).to be_a(Plurimath::Math::Formula)
      expect(outcome.residual_tree.to_asciimath).to eq("sin(1/3) + 6")
      expect(outcome.boundaries.map { |boundary| [boundary[:operation], boundary[:action]] })
        .to eq([["sin", :deferred]])
    end

    it "folds a deferred function's own argument and records each deferral once" do
      outcome = residual("cos(x)*2 + sqrt(2)", { x: Rational(1, 2) })

      expect(outcome.residual_tree.to_asciimath).to eq("cos(1/2) * 2 + sqrt(2)")
      expect(outcome.boundaries.map { |boundary| boundary[:operation] }).to eq(%w[cos sqrt])
    end

    it "folds groups and powers around a deferred subtree" do
      expect(residual("(sin(x) + 1) * 2", { x: Rational(1, 3) }).residual_tree.to_asciimath)
        .to eq("(sin(1/3) + 1) * 2")
      expect(residual("x^2 + sin(y)", { x: 3, y: Rational(1, 4) }).residual_tree.to_asciimath)
        .to eq("9 + sin(1/4)")
      expect(residual("log(x) + (2 + 3)", { x: 2 }).residual_tree.to_asciimath)
        .to eq("log (2) + 5")
    end

    it "carries no residual tree when the evaluation produces a value" do
      outcome = residual("2*3 + 4")

      expect(outcome.value).to eq(10)
      expect(outcome.residual_tree).to be_nil
    end

    it "keeps the explicit deferred representation alongside the residual tree" do
      ast = { "type" => "sqrt", "argument" => { "type" => "number", "value" => "2" } }
      outcome = described_class.new(formula, {}, mode: :strict, unevaluated: [ast]).evaluate

      expect(outcome.unevaluated).to eq([ast])
      expect(outcome.residual_tree.to_asciimath).to eq("sqrt(2)")
    end
  end
end
