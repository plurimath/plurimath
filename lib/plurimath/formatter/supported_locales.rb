# frozen_string_literal: true

module Plurimath
  module Formatter
    class SupportedLocales
      LOCALES = {
        "sr-Cyrl-ME": { decimal: ",", group: "." },
        "sr-Latn-ME": { decimal: ",", group: "." },
        "zh-Hant": { decimal: ".", group: "," },
        "en-001": { decimal: ".", group: "," },
        "en-150": { decimal: ".", group: "," },
        "pt-PT": { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        "nl-BE": { decimal: ",", group: "." },
        "it-CH": { decimal: ".", group: "'", minimum_grouping_digits: 2 },
        "fr-BE": { decimal: ",", group: " " },
        "fr-CA": { decimal: ",", group: " " },
        "fr-CH": { decimal: ",", group: "'" },
        "de-AT": { decimal: ",", group: " " },
        "de-CH": { decimal: ".", group: "'" },
        "en-AU": { decimal: ".", group: "," },
        "en-CA": { decimal: ".", group: "," },
        "en-GB": { decimal: ".", group: "," },
        "en-IE": { decimal: ".", group: "," },
        "en-IN": { decimal: ".", group: ",", secondary_group_digits: 2 },
        "en-NZ": { decimal: ".", group: "," },
        "en-SG": { decimal: ".", group: "," },
        "en-US": { decimal: ".", group: "," },
        "en-ZA": { decimal: ",", group: " " },
        "es-419": { decimal: ".", group: "," },
        "es-AR": { decimal: ",", group: "." },
        "es-CO": { decimal: ",", group: "." },
        "es-MX": { decimal: ".", group: "," },
        "es-US": { decimal: ".", group: "," },
        fil: { decimal: ".", group: "," },
        af: { decimal: ",", group: " " },
        ar: { decimal: ".", group: "," },
        az: { decimal: ",", group: "." },
        be: { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        bg: { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        bn: { decimal: ".", group: ",", secondary_group_digits: 2 },
        bo: { decimal: ".", group: "," },
        bs: { decimal: ",", group: "." },
        ca: { decimal: ",", group: "." },
        cs: { decimal: ",", group: " " },
        cy: { decimal: ".", group: "," },
        da: { decimal: ",", group: "." },
        de: { decimal: ",", group: "." },
        el: { decimal: ",", group: "." },
        en: { decimal: ".", group: "," },
        eo: { decimal: ",", group: " " },
        es: { decimal: ",", group: ".", minimum_grouping_digits: 2 },
        et: { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        eu: { decimal: ",", group: "." },
        fa: { decimal: ".", group: "," },
        fi: { decimal: ",", group: " " },
        fr: { decimal: ",", group: " " },
        ga: { decimal: ".", group: "," },
        gl: { decimal: ",", group: " " },
        gu: { decimal: ".", group: ",", secondary_group_digits: 2 },
        he: { decimal: ".", group: "," },
        hi: { decimal: ".", group: ",", secondary_group_digits: 2 },
        hr: { decimal: ",", group: "." },
        hu: { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        hy: { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        id: { decimal: ",", group: "." },
        is: { decimal: ",", group: "." },
        it: { decimal: ",", group: ".", minimum_grouping_digits: 2 },
        ja: { decimal: ".", group: "," },
        ka: { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        kk: { decimal: ",", group: " " },
        km: { decimal: ".", group: "," },
        kn: { decimal: ".", group: "," },
        ko: { decimal: ".", group: "," },
        lo: { decimal: ",", group: "." },
        lt: { decimal: ",", group: " " },
        lv: { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        mk: { decimal: ",", group: "." },
        mr: { decimal: ".", group: ",", secondary_group_digits: 2 },
        ms: { decimal: ".", group: "," },
        mt: { decimal: ".", group: "," },
        my: { decimal: ".", group: "," },
        nb: { decimal: ",", group: " " },
        nl: { decimal: ",", group: "." },
        pl: { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        pt: { decimal: ",", group: "." },
        ro: { decimal: ",", group: "." },
        ru: { decimal: ",", group: " " },
        sk: { decimal: ",", group: " " },
        sl: { decimal: ",", group: ".", minimum_grouping_digits: 2 },
        sq: { decimal: ",", group: " ", minimum_grouping_digits: 2 },
        sr: { decimal: ",", group: "." },
        sv: { decimal: ",", group: " " },
        sw: { decimal: ".", group: "," },
        ta: { decimal: ".", group: ",", secondary_group_digits: 2 },
        th: { decimal: ".", group: "," },
        tr: { decimal: ",", group: "." },
        uk: { decimal: ",", group: " " },
        ur: { decimal: ".", group: "," },
        vi: { decimal: ",", group: "." },
        xh: { decimal: ".", group: " " },
        zh: { decimal: ".", group: "," },
        zu: { decimal: ".", group: "," },
      }.transform_values(&:freeze).freeze

      # Decimal separators the parsers accept in addition to the formatting
      # table: the frozen parser fixtures (latex-parser-119, ...) parse Arabic
      # decimals such as 1٫2 as one Number under locale :ar, whose CLDR
      # default numbering system reports "." instead.
      PARSING_DECIMALS = {
        ar: "٫",
      }.freeze

      class << self
        def decimal_for(locale, default:)
          symbols_for(locale).fetch(:decimal, default)
        end

        # The decimal separator recognized in input under +locale+.
        def parsing_decimal_for(locale, default:)
          PARSING_DECIMALS.fetch(key_for(locale), decimal_for(locale, default: default))
        end

        def symbols_for(locale)
          locale_key = key_for(locale)
          return {} unless locale_key

          LOCALES.fetch(locale_key)
        end

        def key_for!(locale)
          locale_key = key_for(locale)
          return locale_key if locale.nil? || locale_key

          raise Plurimath::Errors::UnsupportedLocale.new(locale, LOCALES.keys)
        end

        def key_for(locale)
          return locale if LOCALES.key?(locale)

          symbol_key = locale.to_sym if locale.respond_to?(:to_sym)
          symbol_key if LOCALES.key?(symbol_key)
        end
      end
    end
  end
end
