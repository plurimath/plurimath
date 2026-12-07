require "spec_helper"

# Replays unitsml/unitsml-testsuite corpora/features/evaluator-modes/v1
# (plurimath#543): each row evaluates a formula under the approximate or the
# strict mode and pins the value and its exactness, the ordered boundary
# records, the unevaluated subtrees and the strict-mode residual tree. Point
# EVALUATOR_MODES_CORPUS_DIR at that directory to run it.
RSpec.describe Plurimath::Math::Evaluation::Evaluator do
  let(:dir) { ENV.fetch("EVALUATOR_MODES_CORPUS_DIR", nil) }
  let(:cases) { JSON.parse(File.read(File.join(dir, "vectors.json"))).fetch("cases") }

  before do
    skip "set EVALUATOR_MODES_CORPUS_DIR to corpora/features/evaluator-modes/v1" unless dir
  end

  def encode(value)
    case value
    when true, false, nil, Integer, String then value
    when Symbol then value.to_s
    when Rational then { "rational" => [value.numerator.to_s, value.denominator.to_s] }
    when Float then { "binary64" => [value].pack("G").unpack1("H*") }
    when BigDecimal then { "decimal" => value.to_s("F") }
    when Array then value.map { |item| encode(item) }
    when Hash then value.to_h { |key, item| [key.to_s, encode(item)] }
    else raise "unencoded #{value.class}"
    end
  end

  def decode(value)
    case value
    when Array then value.map { |item| decode(item) }
    when Hash
      return Rational(value.fetch("rational").first, value.fetch("rational").last) if value.key?("rational")
      return [value.fetch("binary64")].pack("H*").unpack1("G") if value.key?("binary64")
      return BigDecimal(value.fetch("decimal")) if value.key?("decimal")

      value.to_h { |key, item| [key, decode(item)] }
    else value
    end
  end

  def replay(row)
    input = row.fetch("input")
    expected = row.fetch("expected")
    formula = Plurimath::Math.parse(input.fetch("formula"), :asciimath)
    bindings = decode(input.fetch("bindings"))
    mode = input.fetch("mode").to_sym

    if expected.fetch("outcome") == "raised"
      error = begin
        formula.evaluate(bindings, mode: mode)
        nil
      rescue StandardError => e
        e
      end
      expect(error&.class&.name).to eq(expected.fetch("error_class")), row["id"]
      return
    end

    outcome = formula.evaluate(bindings, mode: mode)
    if expected.fetch("outcome") == "deferred"
      expect(outcome).to be_deferred, row["id"]
    else
      expect(outcome.deferred?).to be(false), row["id"]
      expect(outcome.value).to eq(decode(expected.fetch("value"))), row["id"]
      expect(outcome.exact?).to be(expected.fetch("exact")), row["id"]
    end
    expect(encode(outcome.boundaries)).to eq(expected.fetch("boundaries")), row["id"]
    expect(outcome.unevaluated).to eq(expected["unevaluated"]), row["id"]
    expect(outcome.residual_tree&.to_asciimath).to eq(expected["residual_tree"]), row["id"]
  end

  it "names every row once" do
    expect(cases.map { |row| row.fetch("id") }.uniq.length).to eq(cases.length)
  end

  it "replays every row" do
    expect(cases).not_to be_empty

    cases.each { |row| replay(row) }
  end
end
