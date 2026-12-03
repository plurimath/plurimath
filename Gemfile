source "https://rubygems.org"

# Specify your gem's dependencies in plurimath.gemspec
gemspec

# The quoted uncertainty channel (amath#17) ships in amath 0.2.1, resolved
# from RubyGems; the gemspec floor (amath >= 0.2.2, < 0.3) admits it.
gem "canon"
gem "fiddle", "~> 1.1"
# Candidate adds boxed parsing; replace this development pin after latexmath#72 is released.
gem "latexmath", github: "plurimath/latexmath", ref: "b013c397b6dd68d953a43edb757efc43d4281d64"
gem "leptris" # third XML engine under test (spec_helper runs each example per engine)
# The logifos render engine (`Formula#render(engine: :logifos)`): MathML to
# SVG through the logifos native library the caller supplies with
# library_path: and fonts:. Git-pinned until `logifos` ships to RubyGems;
# intentionally NOT a gemspec runtime dependency so logifos-less installs
# keep working. For local dev against an in-progress checkout:
#   bundle config set --local local.logifos /path/to/logifos-ruby
gem "logifos", github: "logifos/logifos-ruby", ref: "5a79ddfc85462d1763963a63a827072be9fdb242"
# gem "lutaml-model", github: "lutaml/lutaml-model", branch: "main"
gem "oga"
# spec_helper selects the Nokogiri adapter directly.
gem "nokogiri"
# gem "omml", github: "plurimath/omml", branch: "main"
gem "opal-rspec", "~> 1.1.0a"
gem "ox"
gem "parsanol"
# The locale-symbol authority for the number formatter (plurimath#641):
# CLDR 49 via Rhoella.number_symbols, with the hand table as the
# fallback for runtimes that cannot load rhoella's native binding
# (Opal) or lack the optional rhoella-cldr data package. Native
# extensions are intentionally NOT gemspec runtime dependencies so
# Opal builds and rhoella-less installs keep working.
gem "rhoella", "~> 0.2.1"
gem "rhoella-cldr", "~> 0.2.2"
gem "rhoella-dictionaries", "~> 0.1.0"
gem "umath", "~> 0.1"
# Qualify the serialized quantity profile against the exact conversion producer.
# Remove this development pin when the exact fractional conversion ships.
gem "unitsml", github: "unitsml/unitsml-ruby", ref: "206b7732d3b457b54e22c13e6c7f19f1f721b0c1"
gem "rake", "~> 12.0"
gem "rspec", "~> 3.0"
gem "rubocop-performance"
gem "rubocop-rake"
gem "rubocop-rspec"
gem "simplecov", require: false, group: :test
gem "irb", group: :development
