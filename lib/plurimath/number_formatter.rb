# frozen_string_literal: true

module Plurimath
  class NumberFormatter
    RHOELLA_LOCALE_CACHE = {}

    attr_accessor :locale, :localize_number, :symbols, :precision, :authority

    def initialize(
      locale = "en",
      localize_number: nil,
      symbols: {},
      precision: nil,
      authority: nil
    )
      @locale = supported_locale(locale)
      @localize_number = localize_number
      @symbols = symbols
      @precision = precision
      @authority = authority
    end

    def localized_number(
      number_string,
      locale: @locale,
      precision: @precision,
      format: {},
      authority: @authority
    )
      result = formatted_number(
        number_string,
        locale: locale,
        precision: precision,
        format: format,
        authority: authority,
      )
      result.to_s
    end

    # `authority:` selects a number authority (Formatter::Numbers::Authorities
    # — the publication conventions of ISO, ITU, BIPM as data, plurimath#657);
    # with one selected, `format:` may name one of its declared formats
    # ("iso-5") instead of carrying inline options. Opt-in: without an
    # authority the output is unchanged.
    def formatted_number(
      number_string,
      locale: @locale,
      precision: @precision,
      format: {},
      authority: @authority
    )
      locale = supported_locale(locale)
      format, named_format = resolved_format(format, authority)
      format = validated_format(format)
      base = format.fetch(:base, Formatter::Numbers::Base::DEFAULT_BASE)
      source = Formatter::Numbers::Source.new(number_string, base: base)
      options = format_options(source, locale, precision, format, authority, named_format)

      if options.notation_supported?
        return notation_renderer(options).render(source, options.notation)
      end

      render_localized_number(source, options)
    end

    # Formula-aware entry point. Returns a FormattedNumber,
    # FormattedNotation, or String. Override in subclasses that need the
    # Formula/Number context for rendering decisions; the default delegates
    # to #formatted_number with the merged format hash.
    def format_number(_formula, number, format: {}, authority: @authority)
      # custom formatters override formatted_number with the two-argument
      # contract; the authority travels only when one is in play (the
      # constructor default already covers the formatter's own)
      return formatted_number(number.value.to_s, format: format) unless authority

      formatted_number(number.value.to_s, format: format, authority: authority)
    end

    def number_symbols_reader(locale: @locale)
      symbols_for(supported_locale(locale), {})
    end

    private

    # `format:` is the inline options Hash or, with an authority selected,
    # the String/Symbol name of a format it declares (resolved in
    # authority_options); without one a String stays the caller error it
    # always was.
    def resolved_format(format, authority)
      case format
      when String, Symbol then authority ? [{}, format] : [format, nil]
      else [format, nil]
      end
    end

    def format_options(source, locale, precision, format, authority, named_format)
      Formatter::Numbers::FormatOptions.new(
        source,
        symbols: symbols_for(locale, format, authority: authority, named_format: named_format),
        precision: precision,
        precision_resolver: precision_resolver,
      )
    end

    # The authority's options for the locale, with its named format layered
    # over them; nothing without an authority.
    def authority_options(authority, locale, named_format)
      return {} if authority.nil?

      record = Formatter::Numbers::Authorities.fetch(authority)
      options = record.options_for(locale)
      named_format ? options.merge(record.format(named_format)) : options
    end

    def notation_renderer(options)
      Formatter::Numbers::NotationRenderer.new(options)
    end

    def precision_resolver
      @precision_resolver ||= Formatter::Numbers::PrecisionResolver.new
    end

    def render_localized_number(source, options)
      Formatter::Numbers::NumberRenderer.new(
        source,
        options,
      ).format
    end

    def symbol_resolver(locale)
      Formatter::Numbers::SymbolResolver.new(
        locale,
        symbols: validated_symbols(symbols),
        localize_number: validated_localize_number(localize_number),
      )
    end

    # The locale config (rhoella's CLDR number config, or the hand table)
    # ⊕ the authority's options for the locale ⊕ its named format ⊕ the
    # caller's override symbols and localize_number template ⊕ the inline
    # options — later layers win; FormatOptions validates the merged set
    # like any caller-supplied options.
    def symbols_for(locale, format, authority: nil, named_format: nil)
      base = resolved_base_symbols(locale, authority, named_format)
      format.empty? ? base.dup : base.merge(format)
    end

    def resolved_base_symbols(locale, authority, named_format)
      current_symbols = validated_symbols(symbols)
      current_localize = validated_localize_number(localize_number)
      if @resolved_symbols_snapshot != current_symbols ||
         @resolved_localize_snapshot != current_localize
        @resolved_base_cache = {}
        @resolved_symbols_snapshot = current_symbols.dup.freeze
        @resolved_localize_snapshot = current_localize&.dup.freeze
      end
      key = [locale, authority, named_format]
      @resolved_base_cache[key] ||= symbol_resolver(locale)
        .resolve(authority: authority_options(authority, locale, named_format))
        .freeze
    end

    # Locale always falls back to :en for any unsupported value, including
    # nil and non-string/symbol types; it never raises. rhoella's baked
    # locale set is the authority (plurimath#649); the hand table covers
    # the runtimes without rhoella data (Opal / no rhoella-cldr).
    def supported_locale(locale)
      return @locale if defined?(@locale) && !@locale.nil? && locale.equal?(@locale)
      return :en unless locale.is_a?(String) || locale.is_a?(Symbol)

      sym = locale.to_sym
      return sym if rhoella_locale?(sym)
      return sym if Formatter::SupportedLocales::LOCALES.key?(sym)

      :en
    end

    def rhoella_locale?(sym)
      return RHOELLA_LOCALE_CACHE[sym] if RHOELLA_LOCALE_CACHE.key?(sym)

      RHOELLA_LOCALE_CACHE[sym] = begin
        require "rhoella"
        !::Rhoella.number_symbols(sym.to_s).nil?
      rescue LoadError, ::Rhoella::CldrError
        false
      end
    end

    def validated_format(format)
      return {} if format.nil?
      unless format.is_a?(Hash)
        raise Plurimath::ConfigurationError.new(
          :invalid_formatter_option,
          option: :format,
          value: format,
          supported: "a Hash of formatter options",
        )
      end

      format
    end

    def validated_localize_number(value)
      return value if value.nil? || value.is_a?(String)

      raise Plurimath::ConfigurationError.new(
        :invalid_formatter_option, option: :localize_number, value: value, supported: "a String"
      )
    end

    def validated_symbols(value)
      return {} if value.nil?
      return value if value.is_a?(Hash)

      raise Plurimath::ConfigurationError.new(
        :invalid_formatter_option, option: :symbols, value: value, supported: "a Hash"
      )
    end
  end
end
