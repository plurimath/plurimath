# frozen_string_literal: true

module Plurimath
  class UnicodeMath
    # The UnicodeMath grammar lives in the umath gem. This class keeps
    # the tree-level entry point for callers that parse without building a
    # Formula (plurimath-testsuite's corpus generator calls Parse.new.parse
    # on Parser#text): it returns the legacy-shaped raw tree and raises
    # Parsanol::ParseFailed for a refusal.
    #
    # The raw tree and the grammar step are umath internals, not its
    # public API (Umath.parse and the typed model are its API); nothing
    # in plurimath's own parsing uses this class.
    class Parse
      ENGINES = { nil => :ruby, ruby: :ruby, native: :native, auto: :auto }.freeze

      # +text+ is grammar input (Parser#text). The Ruby engine parses it
      # directly; the native engine preprocesses its own input, so for
      # :native (and :auto) pass the caller's text as +source+.
      def parse(text, mode: nil, source: nil, **_options)
        Parser.load_umath
        parse_tree(text, ENGINES.fetch(mode), source)
      end

      # The grammar's number rule: a formula that is one number, as the
      # number capture (the factor around it removed). umath has no
      # entry for the rule itself, so anything else is refused.
      def number
        NumberRule.new(self)
      end

      class NumberRule
        NUMBER_KEYS = %i[number decimal_number].freeze

        def initialize(parse)
          @parse = parse
        end

        def parse(text, **options)
          tree = @parse.parse(text, **options)
          factor = tree.is_a?(Hash) && tree.keys == [:factor] ? tree[:factor] : nil
          return factor if factor.is_a?(Hash) && factor.size == 1 && NUMBER_KEYS.include?(factor.keys.first)

          error = Struct.new(:message, :input, :byte_offset).new("Expected a number", text, 0)
          raise Parser.parse_failed(error, text)
        end
      end

      private

      # +text+ is grammar input (Parser#text): the Ruby engine runs its
      # grammar and bindings on it without preprocessing again. The native
      # engine's envelope preprocesses the text it is given, so it takes
      # +source+ (the caller's text +text+ came from) through
      # RawParser.parse; umath exposes no native entry for grammar input.
      def parse_tree(text, engine, source)
        decimal = Plurimath.configuration.decimal
        raw =
          if engine == :ruby
            pre = ::Umath::Preprocessor::Result.new(text: text)
            ::Umath::RawParser.ruby_result(pre, decimal, ::Umath::RawParser.entry_for(decimal)).tree
          else
            unless source
              raise ArgumentError,
                    "the #{engine} engine preprocesses its own input; pass source: " \
                    "the caller's text the grammar input was preprocessed from"
            end

            ::Umath::RawParser.parse(source, decimal: decimal, engine: engine).tree
          end
        Mapper.new.unwrap(raw)
      rescue ::Umath::ParseError => e
        raise Parser.parse_failed(e, text)
      end
    end
  end
end
