require "spec_helper"
require "json"

# The number formatter's shared cases, replayed from the Ruby engine's export
# (plurimath-testsuite `exports/number-formatter.json`, plurimath#664 §3):
# every engine replays the same table, and this is the Ruby half — a
# behaviour change fails here until the export is regenerated, which is what
# the TypeScript and Rust tables derive from.
RSpec.describe "the number formatter's shared export" do
  root = File.expand_path("../../submodules/plurimath-testsuite", __dir__)
  path = File.join(root, "exports", "number-formatter.json")

  # The export writes option keys as strings; the gem reads symbol keys (a
  # string-keyed option is silently ignored, not refused), so the replay
  # symbolizes every hash it hands over — the export's own table has them
  # that way.
  def symbolize(value)
    case value
    when Hash then value.to_h { |key, item| [key.to_sym, symbolize(item)] }
    when Array then value.map { |item| symbolize(item) }
    else value
    end
  end

  def deep_stringify(value)
    case value
    when Hash then value.keys.sort.to_h { |key| [key.to_s, deep_stringify(value[key])] }
    when Array then value.map { |item| deep_stringify(item) }
    when Symbol then value.to_s
    else value
    end
  end

  def build_formatter(kase)
    if kase["profile"] == "standard"
      options = symbolize(kase["symbols"])
        .merge(authority: kase["authority"], format: kase["format"]).compact
      return Plurimath::Formatter::Standard.new(
        locale: kase["locale"], string_format: kase["localize_number"], options: options,
      )
    end

    Plurimath::NumberFormatter.new(
      kase["locale"],
      localize_number: kase["localize_number"],
      symbols: symbolize(kase["symbols"]),
      authority: kase["authority"],
    )
  end

  def replay(kase)
    call = kase["inline"] || (kase["profile"] == "number_formatter" ? kase["format"] : nil) || {}
    call = symbolize(call) unless call.is_a?(String)
    build_formatter(kase).localized_number(kase["input"], format: call)
  end

  it "is exported into the testsuite submodule" do
    expect(File).to exist(path)
  end

  next unless File.exist?(path)

  export = JSON.parse(File.read(path))

  it "records the tables the engine computes" do
    expect(export.fetch("schema")).to eq("plurimath-export/number-formatter/1")
    expect(export.fetch("default_options"))
      .to eq(deep_stringify(Plurimath::Formatter::Standard::DEFAULT_OPTIONS))
    expect(export.fetch("authorities"))
      .to eq(deep_stringify(Plurimath::Formatter::Numbers::Authorities::DATA))
    expect(export.fetch("authorities").keys)
      .to eq(Plurimath::Formatter::Numbers::Authorities.ids.map(&:to_s))
    live_locales = Plurimath::Formatter::SupportedLocales::LOCALES.keys.to_h do |locale|
      resolver = Plurimath::Formatter::Numbers::SymbolResolver.new(
        locale, symbols: {}, localize_number: nil,
      )
      [locale.to_s, deep_stringify(resolver.resolve)]
    end
    expect(export.fetch("locales")).to eq(live_locales)
  end

  it "holds the case table" do
    expect(export.fetch("cases").size).to eq(39)
    expect(export.fetch("cases").count { |kase| kase.key?("error") }).to eq(4)
  end

  export.fetch("cases").each do |kase|
    it "replays #{kase['id']}" do
      if kase["error"]
        expect { replay(kase) }.to raise_error(Plurimath::ConfigurationError) do |error|
          expect(error.message).to eq(kase["error"]["message"])
        end
      else
        expect(replay(kase)).to eq(kase["expected"])
      end
    end
  end
end
