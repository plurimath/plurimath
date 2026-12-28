source "https://rubygems.org"

# Specify your gem's dependencies in plurimath.gemspec
gemspec

# The quoted uncertainty channel (amath#17) ships in amath 0.2.1, resolved
# from RubyGems; the gemspec floor (amath >= 0.2.2, < 0.3) admits it.
gem "canon"
gem "fiddle", "~> 1.1"
# Pinned dev-dependency stack (unpin in the unitsdb data-wave adaptation).
# - leptris 1.10.19.0 segfaults at GC time in its new dh_free ->
#   leptris_document_unabsorb path (leptris/leptris-ruby#807).
# - The unitsdb 2.2.25/2.2.26 + unitsml 0.6.29 + asciiunits 0.1.19 data wave
#   (corrected dimensions, UCUM/canonical/logarithmic conversions) is not yet
#   adapted here: the 0.12.39 unitsml fixtures, the quantity wires and
#   amath's pma asciiunits-artifact checksum are measured against the
#   previous data. The moxml adapter: Moxml prefers leptris when installed.
gem "leptris", "1.10.18.0"
gem "asciiunits", "0.1.18"
gem "unitsdb", "2.2.24"
gem "unitsml", "0.6.28"
# The logifos render engine (`Formula#render(engine: :logifos)`): MathML to
# SVG through the logifos native library the caller supplies with
# library_path: and fonts:. Git-pinned until `logifos` ships to RubyGems;
# intentionally NOT a gemspec runtime dependency so logifos-less installs
# keep working. For local dev against an in-progress checkout:
#   bundle config set --local local.logifos /path/to/logifos-ruby
gem "logifos", github: "logifos/logifos-ruby", ref: "5a79ddfc85462d1763963a63a827072be9fdb242"
# gem "omml", github: "plurimath/omml", branch: "main"
gem "parsanol", "~> 1.7"
# The locale-symbol authority for the number formatter (plurimath#641):
# CLDR 49 via Rhoella.number_symbols, with the hand table as the
# fallback for runtimes that lack the optional rhoella-cldr data package.
# Native extensions are intentionally NOT gemspec runtime dependencies so
# rhoella-less installs keep working.
gem "rhoella", "~> 0.2.2"
gem "rhoella-cldr", "~> 0.2.2"
gem "umath", "~> 0.2.5"
gem "rake", "~> 12.0"
gem "rspec", "~> 3.0"
gem "rubocop-performance"
gem "rubocop-rake"
gem "rubocop-rspec"
gem "simplecov", require: false, group: :test
gem "irb", group: :development
