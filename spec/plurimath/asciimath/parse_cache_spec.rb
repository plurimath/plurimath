# frozen_string_literal: true

require "spec_helper"

# ParseCache#fetch takes a block and a capacity, not Hash#fetch's optional
# default, which Style/RedundantFetchBlock misreads from the method name.
# rubocop:disable Style/RedundantFetchBlock
RSpec.describe Plurimath::Asciimath::ParseCache do
  let(:cache) { described_class.new }

  def cache_in(context)
    context.runtime.derived(described_class) { described_class.new }
  end

  describe "#fetch" do
    it "stores the block value and returns it on the next fetch" do
      calls = 0
      first = cache.fetch("x^2") do
        calls += 1
        :document
      end
      second = cache.fetch("x^2") do
        calls += 1
        :reparsed
      end

      expect([first, second]).to eq(%i[document document])
      expect(calls).to eq(1)
      expect(cache.size).to eq(1)
    end

    it "keeps one value per key" do
      expect(cache.fetch("a") { 1 }).to eq(1)
      expect(cache.fetch("b") { 2 }).to eq(2)
      expect(cache.fetch("a") { 3 }).to eq(1)
      expect(cache.size).to eq(2)
    end

    it "evicts the least recently used entry past the capacity" do
      cache.fetch(:a, capacity: 2) { 1 }
      cache.fetch(:b, capacity: 2) { 2 }
      expect(cache.fetch(:a, capacity: 2) { raise "recomputed" }).to eq(1)
      cache.fetch(:c, capacity: 2) { 3 }

      expect(cache.size).to eq(2)
      expect(cache.fetch(:a, capacity: 2) { raise "recomputed" }).to eq(1)
      expect(cache.fetch(:c, capacity: 2) { raise "recomputed" }).to eq(3)
      expect(cache.fetch(:b, capacity: 2) { :recomputed }).to eq(:recomputed)
    end

    it "uses its default capacity when fetch does not pass one" do
      bounded = described_class.new(2)
      bounded.fetch(:a) { 1 }
      bounded.fetch(:b) { 2 }
      bounded.fetch(:c) { 3 }

      expect(bounded.size).to eq(2)
      expect(bounded.fetch(:a) { :recomputed }).to eq(:recomputed)
      expect(bounded.fetch(:c) { raise "recomputed" }).to eq(3)
    end

    it "stores nothing at capacity 0" do
      calls = 0
      2.times do
        expect(cache.fetch(:key, capacity: 0) do
          calls += 1
          :document
        end).to eq(:document)
      end

      expect(calls).to eq(2)
      expect(cache.size).to eq(0)
    end

    it "does not store a nil block value" do
      expect(cache.fetch(:key) { nil }).to be_nil
      expect(cache.size).to eq(0)
      expect(cache.fetch(:key) { :document }).to eq(:document)
    end

    it "clears every entry" do
      cache.fetch(:a) { 1 }
      cache.fetch(:b) { 2 }

      expect(cache.clear).to be_nil
      expect(cache.size).to eq(0)
    end
  end

  describe "AsciiMath parser caching" do
    def refusal_error
      Plurimath::Asciimath::Parser.new("a/").parse
      nil
    rescue Parslet::ParseFailed => e
      e
    end

    around do |example|
      cache_in(Plurimath::Context.current).clear
      example.run
    ensure
      cache_in(Plurimath::Context.current).clear
    end

    it "stores the parsed bound map and builds an independent Formula per call" do
      first = Plurimath::Math.parse("x^2 + 1", :asciimath)
      second = Plurimath::Math.parse("x^2 + 1", :asciimath)

      expect(second).to eq(first)
      expect(second).not_to equal(first)
      expect(second.to_mathml).to eq(first.to_mathml)

      first.value << Plurimath::Math::Number.new("9")
      expect(Plurimath::Math.parse("x^2 + 1", :asciimath)).to eq(second)
    end

    it "serves a repeated expression from the cache" do
      Plurimath::Math.parse("x^2 + 1", :asciimath)

      key = [:legacy, ".", :ruby, Amath.artifact_path, "x^2 + 1"]
      bound = cache_in(Plurimath::Context.current).fetch(key) do
        raise "expected #{key.inspect} to be cached"
      end

      expect(bound).to be_a(Hash)
      expect(bound[:expression]).to be_a(Hash)
      expect(bound[:decimal]).to eq(".")
    end

    it "keys documents by dialect" do
      expression = "ustd(1.230, 0.004)"
      legacy = Plurimath::Math.parse(expression, :asciimath)
      pma = Plurimath::Math.parse(expression, :pma)

      expect(pma.value.first).to be_a(Plurimath::Math::Function::Uncertainty)
      expect(legacy.to_asciimath).not_to eq(pma.to_asciimath)
      expect(cache_in(Plurimath::Context.current).size).to eq(2)
    end

    it "keys documents by the decimal marker in effect" do
      dot = Plurimath::Math.parse("1,5", :asciimath)
      comma = Plurimath.with_configuration do |config|
        config.locale = :fr
        Plurimath::Asciimath::Parser.new("1,5").parse
      end

      expect(dot.to_asciimath).to eq("1 , 5")
      expect(comma.to_asciimath).to eq("1,5")
      expect(cache_in(Plurimath::Context.current).size).to eq(2)
    end

    it "keys documents by the configured engine" do
      ruby_formula = Plurimath::Math.parse("x^2 + 1", :asciimath)
      auto_formula = Plurimath.with_configuration do |config|
        config.asciimath_engine = :auto
        Plurimath::Math.parse("x^2 + 1", :asciimath)
      end

      expect(auto_formula).to eq(ruby_formula)
      expect(cache_in(Plurimath::Context.current).size).to eq(2)
    end

    it "stores nothing when asciimath_cache_size is 0" do
      Plurimath.with_configuration do |config|
        config.asciimath_cache_size = 0
        expect(Plurimath::Math.parse("x^2 + 1", :asciimath))
          .to be_a(Plurimath::Math::Formula)
      end

      expect(cache_in(Plurimath::Context.current).size).to eq(0)
    end

    it "keeps at most asciimath_cache_size entries" do
      first = nil
      Plurimath.with_configuration do |config|
        config.asciimath_cache_size = 1
        first = Plurimath::Math.parse("x^2 + 1", :asciimath)
        Plurimath::Math.parse("y^2 + 2", :asciimath)
        expect(Plurimath::Math.parse("x^2 + 1", :asciimath)).to eq(first)
      end

      cache = cache_in(Plurimath::Context.current)
      expect(cache.size).to eq(1)
      evicted = [:legacy, ".", :ruby, Amath.artifact_path, "y^2 + 2"]
      expect(cache.fetch(evicted) { :miss }).to eq(:miss)
    end

    it "does not cache a refusal and raises the same error every time" do
      context_cache = cache_in(Plurimath::Context.current)
      first = refusal_error
      second = refusal_error

      expect(first).to be_a(Parslet::ParseFailed)
      expect(second.message).to eq(first.message)
      expect(first.cause).to be_a(Amath::ParseError)
      expect(first.cause.byte_offset).to eq(1)
      expect(second.cause.byte_offset).to eq(1)
      expect(context_cache.size).to eq(0)
    end

    it "keeps a cached expression while another expression is refused" do
      context_cache = cache_in(Plurimath::Context.current)
      expect(Plurimath::Math.parse("a+b", :asciimath))
        .to be_a(Plurimath::Math::Formula)
      expect(context_cache.size).to eq(1)

      expect { Plurimath::Asciimath::Parser.new("a/").parse }
        .to raise_error(Parslet::ParseFailed)
      expect(context_cache.size).to eq(1)
      expect(Plurimath::Math.parse("a+b", :asciimath).to_asciimath)
        .to eq("a + b")
    end
  end
end

# rubocop:enable Style/RedundantFetchBlock
