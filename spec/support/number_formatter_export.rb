# frozen_string_literal: true

require "json"

# The number formatter's shared cases as the Ruby engine's export records
# them (plurimath-testsuite `exports/number-formatter.json`, plurimath#664
# §3): the inputs, the expected strings and the refusals, and the replay
# that answers each input the way an engine does.
module NumberFormatterExport
  ROOT = if RUBY_ENGINE == "opal"
           File.expand_path("submodules/plurimath-testsuite")
         else
           File.expand_path("../../submodules/plurimath-testsuite", __dir__)
         end
  PATH = File.join(ROOT, "exports", "number-formatter.json")

  module_function

  # nil until the submodule carries the export.
  def document
    @document ||= JSON.parse(File.read(PATH)) if File.file?(PATH)
  end

  def cases
    document&.fetch("cases") || []
  end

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

  # "exact" answers through NumberFormatter#exact_number (plurimath#694);
  # the other profiles through localized_number.
  def replay(kase)
    call = kase["inline"] || (kase["profile"] == "number_formatter" ? kase["format"] : nil) || {}
    call = symbolize(call) unless call.is_a?(String)
    formatter = build_formatter(kase)
    return formatter.exact_number(kase["input"], format: call) if kase["profile"] == "exact"

    formatter.localized_number(kase["input"], format: call)
  end
end
