# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Context do
  let(:runtime) { Plurimath::Context::Runtime.new }

  around do |example|
    previous_locale = Plurimath.configuration.locale
    example.run
  ensure
    Plurimath.configuration.locale = previous_locale
  end

  describe ".with" do
    it "binds a context for the block and restores the previous one" do
      other = described_class.new(Plurimath::Configuration.new(locale: "fr-FR"))
      default = described_class.default

      described_class.with(other) do
        expect(described_class.current).to be(other)
      end

      expect(described_class.current).to be(default)
    end

    it "restores the previous context when the block raises" do
      other = described_class.new(Plurimath::Configuration.new(locale: "fr-FR"))

      expect { described_class.with(other) { raise "boom" } }.to raise_error("boom")
      expect(described_class.current).to be(described_class.default)
    end
  end

  describe "configuration scoping" do
    it "runs the block under a copy of the configuration" do
      Plurimath.with_configuration do |config|
        config.locale = "de-DE"
        expect(Plurimath.configuration.locale).to eq("de-DE")
      end

      expect(Plurimath.configuration.locale).not_to eq("de-DE")
    end

    it "keeps the runtime shared with the default context" do
      default_runtime = described_class.current.runtime

      Plurimath.with_configuration do
        expect(described_class.current.runtime).to be(default_runtime)
      end
    end

    it "scopes independent threads without affecting each other" do
      entered = Queue.new
      release = Queue.new
      observed = nil
      thread = Thread.new do
        Plurimath.with_configuration do |config|
          config.locale = "fr-FR"
          entered << true
          release.pop
          observed = Plurimath.configuration.locale
        end
      end
      entered.pop
      expect(Plurimath.configuration.locale).not_to eq("fr-FR")
      release << true
      thread.join

      expect(observed).to eq("fr-FR")
    end
  end

  describe "Runtime" do
    it "freezes a reference table and computes it once" do
      table = runtime.reference(:probe) { { a: "b" } }
      again = runtime.reference(:probe) { { c: "d" } }

      expect(table).to be_frozen
      expect(Ractor.shareable?(table)).to be(true) if defined?(Ractor)
      expect(again).to equal(table)
    end

    it "keeps lazy tables per Ractor unless the main Ractor published one" do
      lazy = runtime.table([:symbols, :asciimath]) { { "a" => "b" } }
      expect(lazy).not_to be_frozen
      expect(runtime.table([:symbols, :asciimath]) { raise "rebuilt" }).to equal(lazy)

      runtime.publish([:symbols, :asciimath], { "a" => "b" })
      expect(runtime.table([:symbols, :asciimath]) { raise "rebuilt" }).to be_frozen
    end

    it "returns the same derived object for the same owner" do
      owner = +"grammar"
      first = runtime.derived(owner) { Object.new }
      expect(runtime.derived(owner) { Object.new }).to equal(first)
    end

    it "round-trips configuration and shared references through a snapshot" do
      runtime.publish(:shared_table, { "x" => 1 })
      source = described_class.new(
        Plurimath::Configuration.new(locale: "de-DE"), runtime: runtime
      )
      snapshot = source.snapshot
      expect(Ractor.shareable?(snapshot)).to be(true) if defined?(Ractor)

      seeded = described_class.from_snapshot(snapshot)

      expect(seeded.configuration.locale).to eq("de-DE")
      expect(seeded.runtime.references_for_snapshot.keys).to include(:shared_table)
      expect(seeded.runtime.reference(:shared_table) { raise "not shared" }).to eq({ "x" => 1 })
      expect(seeded.runtime.derived(+"grammar") { :local }).to eq(:local)
    end

    it "does not carry lazy tables into a snapshot" do
      runtime.table([:symbols, :asciimath]) { { "a" => "b" } }
      snapshot = described_class.new(Plurimath::Configuration.new, runtime: runtime).snapshot

      expect(snapshot[:references]).not_to have_key([:symbols, :asciimath])
    end

    it "tracks one-time load flags" do
      expect(runtime.loaded?(:mml)).to be(false)
      runtime.loaded!(:mml)
      expect(runtime.loaded?(:mml)).to be(true)
    end
  end

  describe "explicit context" do
    it "exposes the context in effect and binds one with with_context" do
      context = described_class.new(Plurimath::Configuration.new(locale: "de-DE"))

      Plurimath.with_context(context) do
        expect(Plurimath.context).to be(context)
        expect(Plurimath.configuration.locale).to eq("de-DE")
      end
      expect(Plurimath.context).to be(described_class.default)
    end

    it "runs Math.parse inside the given context" do
      context = described_class.new(Plurimath::Configuration.new(locale: :ar))

      formula = Plurimath::Math.parse("1٫2", :asciimath, context: context)

      expect(formula.to_asciimath).to eq("1٫2")
      expect(Plurimath.context).to be(described_class.default)
    end
  end

  it "keeps thread-local state to the single context scope" do
    Plurimath.with_configuration do |config|
      config.locale = "fr-FR"
      Plurimath::Math.parse("x^2", :latex)
    end

    expect(Thread.current.keys.grep(/plurimath/)).to be_empty
  end
end
