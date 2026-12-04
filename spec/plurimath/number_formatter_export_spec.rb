# frozen_string_literal: true

require "spec_helper"
require_relative "../support/number_formatter_export"

# The number formatter's shared cases, replayed from the Ruby engine's export
# (plurimath-testsuite `exports/number-formatter.json`, plurimath#664 §3):
# every engine replays the same table, and this is the Ruby half — a
# behaviour change fails here until the export is regenerated, which is what
# the TypeScript and Rust tables derive from.
RSpec.describe NumberFormatterExport do
  it "is exported into the testsuite submodule" do
    expect(File).to exist(described_class::PATH)
  end

  next unless File.exist?(described_class::PATH)

  it "records the tables the engine computes" do
    export = described_class.document
    expect(export.fetch("schema")).to eq("plurimath-export/number-formatter/1")
    expect(export.fetch("default_options"))
      .to eq(described_class.deep_stringify(Plurimath::Formatter::Standard::DEFAULT_OPTIONS))
    expect(export.fetch("authorities"))
      .to eq(described_class.deep_stringify(Plurimath::Formatter::Numbers::Authorities::DATA))
    expect(export.fetch("authorities").keys)
      .to eq(Plurimath::Formatter::Numbers::Authorities.ids.map(&:to_s))
    live_locales = Plurimath::Formatter::SupportedLocales::LOCALES.keys.to_h do |locale|
      resolver = Plurimath::Formatter::Numbers::SymbolResolver.new(locale, symbols: {}, localize_number: nil)
      [locale.to_s, described_class.deep_stringify(resolver.resolve)]
    end
    expect(export.fetch("locales")).to eq(live_locales)
  end

  it "holds the case table" do
    cases = described_class.document.fetch("cases")
    expect(cases.size).to eq(42)
    expect(cases.count { |kase| kase.key?("error") }).to eq(4)
  end

  described_class.cases.each do |kase|
    it "replays #{kase['id']}" do
      if kase["error"]
        expect { described_class.replay(kase) }.to raise_error(Plurimath::ConfigurationError) do |error|
          expect(error.message).to eq(kase["error"]["message"])
        end
      else
        expect(described_class.replay(kase)).to eq(kase["expected"])
      end
    end
  end
end
