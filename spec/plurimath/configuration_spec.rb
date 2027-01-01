# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Configuration do
  around do |example|
    previous_behavior = Plurimath::Deprecation.behavior
    previous_number_formatter = Plurimath.configuration.number_formatter
    example.run
  ensure
    Plurimath::Deprecation.behavior = previous_behavior
    Plurimath.configuration.number_formatter = previous_number_formatter
  end

  describe ".configuration" do
    it "returns the shared configuration" do
      expect(Plurimath.configuration).to be_a(described_class)
    end
  end

  describe ".configure" do
    it "yields the shared configuration" do
      yielded_config = nil

      result = Plurimath.configure do |config|
        yielded_config = config
        :configured
      end

      expect(yielded_config).to be(Plurimath.configuration)
      expect(result).to be(:configured)
    end

    it "allows interacting with deprecation configuration" do
      Plurimath.configure do |config|
        config.deprecation.behavior = :raise
      end

      expect(Plurimath::Deprecation.behavior).to be(:raise)
    end

    it "allows setting a number formatter" do
      formatter = Plurimath::Formatter::Standard.new

      Plurimath.configure do |config|
        config.number_formatter = formatter
      end

      expect(Plurimath.configuration.number_formatter).to be(formatter)
    end
  end

  describe ".with_configuration" do
    it "restores configuration after the block" do
      previous_configuration = Plurimath.configuration.dup
      original_configuration = Plurimath.configuration
      previous_formatter = Plurimath::Formatter::Standard.new(locale: :en)
      temporary_formatter = Plurimath::Formatter::Standard.new(locale: :fr)
      Plurimath.configuration.locale = :en
      Plurimath.configuration.number_formatter = previous_formatter
      yielded_config = nil

      result = Plurimath.with_configuration do |config|
        yielded_config = config
        config.locale = :fr
        config.number_formatter = temporary_formatter
        :configured
      end

      expect(result).to be(:configured)
      expect(yielded_config).not_to be(original_configuration)
      expect(Plurimath.configuration).to be(original_configuration)
      expect(Plurimath.configuration.locale).to be(:en)
      expect(Plurimath.configuration.number_formatter).to be(previous_formatter)
    ensure
      Plurimath.instance_variable_set(:@configuration, previous_configuration)
    end

    it "keeps concurrent thread scopes isolated" do
      previous_limit = Plurimath.configuration.evaluation_max_iterations
      results = Array.new(2) do |i|
        Thread.new do
          Plurimath.with_configuration do |config|
            config.evaluation_max_iterations = 1000 + i
            sleep 0.05
            config.evaluation_max_iterations
          end
        end
      end.map(&:value)

      expect(results.sort).to eq([1000, 1001])
      expect(Plurimath.configuration.evaluation_max_iterations)
        .to eq(previous_limit)
    end
  end

  describe "#deprecation" do
    it "returns the deprecation module" do
      expect(Plurimath.configuration.deprecation).to be(Plurimath::Deprecation)
    end
  end

  describe "#number_formatter" do
    it "defaults to nil" do
      expect(described_class.new.number_formatter).to be_nil
    end
  end

  describe "#locale" do
    it "defaults to nil" do
      expect(described_class.new.locale).to be_nil
    end

    it "uses the configured locale" do
      configuration = described_class.new
      configuration.locale = :fr

      expect(configuration.locale).to be(:fr)
    end
  end

  describe "#decimal" do
    it "defaults to a full stop" do
      expect(described_class.new.decimal).to eq(".")
    end

    it "uses the configured locale decimal separator" do
      configuration = described_class.new
      configuration.locale = :fr

      expect(configuration.decimal).to eq(",")
    end

    it "uses a full stop for an unsupported locale" do
      configuration = described_class.new
      configuration.locale = :unknown

      expect(configuration.decimal).to eq(".")
    end
  end

  describe "#asciimath_cache_size" do
    it "defaults to the bounded parse cache size" do
      expect(described_class.new.asciimath_cache_size).to eq(256)
    end

    it "uses the configured size" do
      configuration = described_class.new(asciimath_cache_size: 64)
      expect(configuration.asciimath_cache_size).to eq(64)

      configuration.asciimath_cache_size = 0
      expect(configuration.asciimath_cache_size).to eq(0)
    end

    it "rejects a negative or non-integer size" do
      expect { described_class.new(asciimath_cache_size: -1) }
        .to raise_error(Plurimath::ConfigurationError, /non-negative Integer/)
      expect { described_class.new(asciimath_cache_size: "256") }
        .to raise_error(Plurimath::ConfigurationError, /non-negative Integer/)
      expect do
        described_class.new.asciimath_cache_size = nil
      end.to raise_error(Plurimath::ConfigurationError, /non-negative Integer/)
    end
  end

  describe "#asciimath_engine" do
    it "defaults to the Ruby engine" do
      expect(described_class.new.asciimath_engine).to eq(:ruby)
    end

    it "uses the configured engine" do
      configuration = described_class.new(asciimath_engine: :native)
      expect(configuration.asciimath_engine).to eq(:native)

      configuration.asciimath_engine = :auto
      expect(configuration.asciimath_engine).to eq(:auto)
    end

    it "rejects an unknown engine" do
      expect { described_class.new(asciimath_engine: :bogus) }
        .to raise_error(Plurimath::ConfigurationError,
                        /unsupported AsciiMath engine/)
      expect do
        described_class.new.asciimath_engine = "ruby"
      end.to raise_error(Plurimath::ConfigurationError,
                         /unsupported AsciiMath engine/)
    end
  end

  describe "snapshot" do
    it "round-trips the AsciiMath settings" do
      source = described_class.new(asciimath_cache_size: 32,
                                   asciimath_engine: :auto)
      restored = described_class.from_snapshot(source.snapshot)

      expect(restored.asciimath_cache_size).to eq(32)
      expect(restored.asciimath_engine).to eq(:auto)
    end
  end
end
