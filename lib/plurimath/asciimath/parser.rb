# frozen_string_literal: true

module Plurimath
  class Asciimath
    class Parser
      attr_accessor :text, :dialect

      # pma text goes to amath unchanged; the substitutions below are
      # dialect L spellings only.
      def initialize(text, dialect: :legacy)
        @dialect = dialect
        @text = dialect == :pma ? text : legacy_text(text)
      end

      def legacy_text(text)
        text
          &.gsub(/(\|:|:\|)/, "|")
          &.gsub(/(\{:)/, "ℒ")
          &.gsub(/(:\})/, "ℛ")
          &.gsub(/(\(:)/, "ᑕ")
          &.gsub(/(:\))/, "ᑐ")
      end
      private :legacy_text

      # The amath gem parses #text (dialect L, the configured engine); Mapper
      # turns the parse into a Formula. Dialect L reads the bound attribute
      # map Amath.parse_bound returns (the tree the typed model is built
      # from), so the mapper does not pay for one LUTAML model object per
      # node; pma reads the typed model of Amath.parse_model. A grammar
      # refusal raises Parslet::ParseFailed at the position amath reports in
      # #text.
      #
      # The parse is memoised per Ractor (see ParseCache), so a repeated
      # expression skips the grammar; the Formula is always built fresh from
      # the cached parse.
      def parse
        Parse.new.load_amath
        parse_with_amath
      end

      private

      # pma numbers always use the full stop, whatever the locale.
      def parse_with_amath
        configuration = Plurimath.configuration
        decimal = dialect == :pma ? "." : configuration.decimal
        engine = configuration.asciimath_engine
        parsed = parsed_for(
          decimal, engine, configuration.asciimath_cache_size
        )
        Mapper.new.call(parsed, text)
      rescue ::Amath::ParseError => e
        raise Parse.parse_failed(e, text)
      end

      # The parse of #text: from this Ractor's parse cache when it is
      # enabled, else a fresh parse. Only a successful parse is stored, so a
      # refusal leaves no entry behind and raises on every call.
      def parsed_for(decimal, engine, cache_size)
        return parse_document(decimal, engine) if cache_size.zero?

        parse_cache.fetch(
          [dialect, decimal, engine, ::Amath.artifact_path, text],
          capacity: cache_size,
        ) { parse_document(decimal, engine) }
      end

      # Dialect L's bound attribute map (Amath.parse_bound), or pma's typed
      # document (Amath.parse_model).
      def parse_document(decimal, engine)
        if dialect == :pma
          ::Amath.parse_model(text, dialect: :pma, engine: engine,
                                    decimal: decimal)
        else
          ::Amath.parse_bound(text, decimal: decimal, engine: engine)
        end
      end

      # The parse memo belongs to the Ractor's Runtime and is never shared.
      def parse_cache
        Plurimath::Context.current.runtime.derived(ParseCache) { ParseCache.new }
      end
    end
  end
end
