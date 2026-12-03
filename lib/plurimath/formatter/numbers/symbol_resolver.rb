# frozen_string_literal: true

module Plurimath
  module Formatter
    module Numbers
      # Merges locale defaults, explicit symbols, and localize_number templates
      # into a fresh symbol hash for one formatter call.
      class SymbolResolver
        LOCALIZE_NUMBER_REGEX = %r{(?<group>[^#])?(?<groupdigits>#+0)(?<decimal>.)(?<fractdigits>#+)(?<fractgroup>[^#])?}
        TABLE_KEYS = %i[decimal group plusSign minusSign percentSign].freeze
        LOCALE_SYMBOLS_CACHE = {}

        def initialize(locale, symbols:, localize_number:)
          @locale = locale
          @symbols = symbols
          @localize_number = localize_number
        end

        # locale symbols (rhoella's CLDR config, or the hand table) ⊕ the
        # number authority's options for the locale ⊕ the caller's override
        # symbols ⊕ the localize_number template — later layers win.
        def resolve(authority: {})
          base = locale_symbols
          result = authority.empty? ? base.dup : base.merge(authority)
          overrides = override_symbols_hash
          result.merge!(overrides) unless overrides.empty?
          loc = localize_number_symbols
          result.merge!(loc) unless loc.empty?
          result
        end

        private

        attr_reader :locale, :symbols, :localize_number

        # CLDR 49 via rhoella is the locale-symbol authority (plurimath#641,
        # the rhoella alignment): rhoella resolves every locale this table
        # carries, matching 87/96 byte-for-byte and correcting the rest to
        # current CLDR (en-ZA's comma decimal, ar/fa Arabic-Indic
        # separators, the Swiss groupings). The number config also carries
        # the grouping the locale's decimal pattern states (plurimath#659,
        # rhoella#35): the secondary size of the Indian 3-2-2 pattern and
        # minimumGroupingDigits. The hand table serves only the runtimes
        # that cannot load rhoella (Opal) or lack the optional rhoella-cldr
        # data package — the same fallback law as the logifos renderer.
        def locale_symbols
          sym = locale.to_sym
          LOCALE_SYMBOLS_CACHE[sym] ||=
            (rhoella_locale_symbols ||
             Formatter::SupportedLocales::LOCALES[sym].dup).freeze
        end

        def rhoella_locale_symbols
          return nil if RUBY_ENGINE == "opal"

          require "rhoella"
          config = ::Rhoella.number_format(locale.to_s) or return nil
          symbols = config["symbols"] or return nil
          TABLE_KEYS.filter_map { |key| [key, symbols[key.to_s]] if symbols[key.to_s] }
                    .to_h
                    .merge(grouping_config(config))
        rescue LoadError, ::Rhoella::CldrError
          nil
        end

        def grouping_config(config)
          grouping = config["grouping"] || {}
          resolved = { group_digits: grouping["primary"] }
          resolved[:secondary_group_digits] = grouping["secondary"] if grouping["secondary"]
          minimum = config["minimum_grouping_digits"].to_i
          resolved[:minimum_grouping_digits] = minimum if minimum > 1
          resolved
        end

        def override_symbols_hash
          return {} unless symbols

          symbols.respond_to?(:to_h) ? symbols.to_h : symbols
        end

        def localize_number_symbols
          localize_number or return {}
          match = LOCALIZE_NUMBER_REGEX.match(localize_number) or return {}
          {
            decimal: match[:decimal],
            group_digits: match[:groupdigits].size,
            # the template states the grouping completely: one size, from
            # four digits on — it overrides the locale's secondary size and
            # minimumGroupingDigits
            secondary_group_digits: 0,
            minimum_grouping_digits: 1,
            fraction_group_digits: match[:fractdigits].size,
            group: normalize_space(match[:group] || ""),
            fraction_group: normalize_space(match[:fractgroup] || ""),
          }.compact
        end

        def normalize_space(value)
          value == " " ? "\u00A0" : value
        end
      end
    end
  end
end
