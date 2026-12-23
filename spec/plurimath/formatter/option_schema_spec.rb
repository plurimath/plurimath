# frozen_string_literal: true

require "spec_helper"

# The option schema is the one definition of the formatter option vocabulary
# (plurimath#747): Formatter::Standard::DEFAULT_OPTIONS, the standard
# profile's defaults layer, FormatOptions' validation and its fallbacks and
# digit-affecting keys all derive from it, and the export publishes it for
# the other engines.
RSpec.describe Plurimath::Formatter::OptionSchema do
  let(:options) { described_class::OPTIONS }
  let(:format_options) { Plurimath::Formatter::Numbers::FormatOptions }

  it "describes every option: type, defaults, description and digit-affecting flag" do
    expect(options).not_to be_empty
    options.each do |name, spec|
      expect(%i[separator integer symbol enum base hex_capital]).to include(spec[:type]), name.to_s
      expect(spec[:description]).to be_a(String), name.to_s
      expect(spec[:description]).not_to be_empty, name.to_s
      expect([true, false]).to include(spec[:digit_affecting]), name.to_s
      expect([true, false]).to include(spec[:defaults_layer]), name.to_s
      expect(spec).to have_key(:fallback), name.to_s
      next unless spec[:type] == :enum

      expect(spec[:values]).to be_a(Array), name.to_s
      expect(spec[:values]).not_to be_empty, name.to_s
      expect(spec[:values]).to all(be_a(Symbol)), name.to_s
    end
  end

  it "defines the standard profile vocabulary and its defaults layer" do
    expect(described_class.default_options)
      .to eq(Plurimath::Formatter::Standard::DEFAULT_OPTIONS)
    expect(described_class.default_options.keys.size).to eq(17)
    expect(described_class.defaults_layer_keys.size).to eq(15)
    expect(described_class.defaults_layer_keys).not_to include(:precision, :digit_count)
  end

  it "is the source of FormatOptions' digit-affecting keys and fallbacks" do
    expect(format_options::DIGIT_AFFECTING_KEYS)
      .to eq(described_class.digit_affecting_keys)
    expect(format_options::DEFAULT_DECIMAL).to eq(described_class.fallback(:decimal))
    expect(format_options::DEFAULT_GROUP).to eq(described_class.fallback(:group))
    expect(format_options::DEFAULT_GROUP_DIGITS).to eq(described_class.fallback(:group_digits))
    expect(format_options::DEFAULT_PADDING).to eq(described_class.fallback(:padding))
    expect(format_options::DEFAULT_TIMES).to eq(described_class.fallback(:times))
    expect(format_options::DEFAULT_EXPONENT_SEPARATOR).to eq(described_class.fallback(:e))
  end

  it "validates non-negative integers for the :integer options" do
    options.select { |_, spec| spec[:type] == :integer }.each_key do |key|
      expect { format_options.new(symbols: { key => -1 }).public_send(key) }
        .to raise_error(Plurimath::ConfigurationError, /formatter option :#{key}/),
            "expected #{key} to refuse a negative value"
      expect { format_options.new(symbols: { key => true }).public_send(key) }
        .to raise_error(Plurimath::ConfigurationError, /formatter option :#{key}/),
            "expected #{key} to refuse a boolean"
    end
  end

  it "validates the :separator options refuse booleans and accept text or nil" do
    options.select { |_, spec| spec[:type] == :separator }.each_key do |key|
      expect { format_options.new(symbols: { key => true }).public_send(key) }
        .to raise_error(Plurimath::ConfigurationError, /formatter option :#{key}/),
            "expected #{key} to refuse a boolean"
    end
  end

  it "validates the :symbol options accept String/Symbol and refuse other types" do
    options.select { |_, spec| spec[:type] == :symbol }.each_key do |key|
      expect { format_options.new(symbols: { key => 5 }).public_send(key) }
        .to raise_error(Plurimath::ConfigurationError, /formatter option :#{key}/),
            "expected #{key} to refuse an integer"
      expect { format_options.new(symbols: { key => true }).public_send(key) }
        .to raise_error(Plurimath::ConfigurationError, /formatter option :#{key}/),
            "expected #{key} to refuse a boolean"
    end
  end

  it "restricts the :enum options to their schema values" do
    options.select { |_, spec| spec[:type] == :enum }.each do |name, spec|
      spec[:values].each do |value|
        expect(format_options.new(symbols: { name => value }).public_send(name)).to eq(value)
      end
      expect { format_options.new(symbols: { name => "drop" }).public_send(name) }
        .to raise_error(Plurimath::ConfigurationError,
                        /formatter option :#{name} \(expected one of #{spec[:values].join(', ')}\)/)
    end
  end

  it "exports the schema as strings and nulls" do
    exported = described_class.export
    expect(exported.keys).to eq(options.keys.map(&:to_s))
    exported.each_value do |spec|
      expect(spec["type"]).to be_a(String)
      expect(spec["digit_affecting"]).to be(true).or be(false)
      expect(spec["defaults_layer"]).to be(true).or be(false)
      expect(spec["description"]).to be_a(String)
      expect(spec["values"]).to all(be_a(String)) if spec.key?("values")
    end
    expect(exported["hanging"]).to include("type" => "enum", "default" => "isolate",
                                           "values" => %w[isolate fold])
    expect(exported["times"]).to include("default" => "x", "fallback" => "\u{d7}")
    expect(exported["base"]).to include("fallback" => 10)
    expect(exported["base"]).not_to have_key("default")
  end
end
