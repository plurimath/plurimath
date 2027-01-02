# frozen_string_literal: true

require "spec_helper"
require "amath"

# AsciiMath parsing reads amath's bound attribute map (dialect L) or typed
# model (pma); the raw tree stays a separate, tree-level entry point
# (Asciimath::Parse) that parsing does not use.
RSpec.describe Plurimath::Asciimath::Mapper do
  inputs = [
    "x",
    "sum_(i=1)^n i^2",
    "(a",
    "((a,b),(c,d))",
    "sqrt(1.5) + frac{1}{2}",
    "\"text\" bb(X) color(red)(y)",
  ].freeze

  def raw_formula(input)
    text = Plurimath::Asciimath::Parser.new(input).text
    tree = Plurimath::Asciimath::Parse.new.parse(text)
    value = described_class::Rules.new.apply(tree)
    value.is_a?(Plurimath::Math::Formula) ? value : Plurimath::Math::Formula.new(value)
  end

  it "parses through Amath.parse_bound with dialect L on the Ruby engine" do
    # The parse cache is exercised by parse_cache_spec; this example asserts
    # the amath call itself, so it runs with the cache off.
    previous_cache_size = Plurimath.configuration.asciimath_cache_size
    Plurimath.configuration.asciimath_cache_size = 0
    allow(Amath).to receive(:parse_bound).and_call_original
    allow(Amath).to receive(:parse_model).and_call_original
    allow(Amath::Parser).to receive(:raw).and_call_original

    Plurimath::Math.parse("a+b", :asciimath)

    expect(Amath).to have_received(:parse_bound)
      .with("a+b", engine: :ruby, decimal: ".").once
    expect(Amath).not_to have_received(:parse_model)
    expect(Amath::Parser).not_to have_received(:raw)
  ensure
    Plurimath.configuration.asciimath_cache_size = previous_cache_size
  end

  it "maps a bound attribute map to the same Formula as the typed model" do
    input = "sum_(i=1)^n i^2"
    bound = Amath.parse_bound(input, decimal: ".", engine: :ruby)
    model = Amath.parse_model(input, dialect: :legacy, decimal: ".", engine: :ruby)

    expect(described_class.new.call(bound, input))
      .to eq(described_class.new.call(model, input))
  end

  inputs.each do |input|
    it "builds the same Formula as the raw tree for #{input}" do
      expect(Plurimath::Math.parse(input, :asciimath)).to eq(raw_formula(input))
    end
  end

  it "builds an empty Formula for empty input" do
    expect(Plurimath::Math.parse("", :asciimath)).to eq(raw_formula(""))
  end

  it "raises Parslet::ParseFailed for a refusal, as the raw tree does" do
    expect { Plurimath::Asciimath::Parser.new("a/").parse }
      .to raise_error(Parslet::ParseFailed)
  end

  describe "rule dispatch index" do
    it "groups every rule once under its pattern's sorted key set, in rule order" do
      rules = described_class::Rules.rules
      index = described_class::Rules.rule_index

      expect(index.values.flatten(1).size).to eq(rules.size)
      index.each do |keys, group|
        group.map(&:first).each do |pattern|
          expect(pattern.instance_variable_get(:@pattern).keys.sort).to eq(keys)
        end
        positions = group.map do |pattern, block|
          rules.index { |p, b| p.equal?(pattern) && b.equal?(block) }
        end
        expect(positions).to eq(positions.sort)
      end
      expect(index.values.flatten(1)).to match_array(rules)
    end
  end
end
