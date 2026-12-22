# frozen_string_literal: true

module Plurimath
  class Latex
    # The LaTeX grammar lives in the latexmath gem. This class keeps the
    # tree-level entry point for callers that parse without building a
    # Formula (plurimath-testsuite's corpus generator calls
    # Parse.new.parse on Parser#text): it returns latexmath's legacy-shaped
    # raw tree and raises Parsanol::ParseFailed with a cause at the
    # grammar's rejection position.
    #
    # The raw tree and the grammar step are latexmath internals, not its public API
    # (Latexmath.parse and the typed model are its API); nothing in plurimath's own
    # parsing uses this class.
    class Parse
      ENGINES = { nil => :auto, ruby: :ruby, native: :native }.freeze

      def parse(text, mode: nil, **_options)
        Parser.load_latexmath
        parse_tree(text, ENGINES.fetch(mode))
      end

      private

      # +text+ is grammar input (Parser#text). The Ruby engine runs on it as
      # prepared text. The native engine's envelope preprocesses its input,
      # so it is used only when that preprocessing is idempotent on +text+;
      # otherwise the Ruby engine preserves the raw-tree contract.
      def parse_tree(text, engine)
        mode = ::Latexmath::Engine.resolve(engine)
        return ruby_tree(text) unless mode == :native
        return ruby_tree(text) unless preprocessed_input?(text)

        native_tree(text, engine)
      rescue ::Latexmath::ParseError => e
        raise Parser.parse_failed(e, text)
      end

      def preprocessed_input?(text)
        ::Latexmath::Preprocessor.call(text) == text
      end

      def ruby_tree(text)
        loaded = ::Latexmath.artifacts
        entry = ::Latexmath::RawParser.entry_for(Plurimath.configuration.decimal)
        input = ::Latexmath::RawParser.grammar_input(text)
        shape = ::Latexmath::Engine.run(loaded.parse, entry, input, source: input)
        raw = loaded.bindings.apply(entry, shape)
          .fetch(::Latexmath::Configuration::TREE_CAPTURE)
        ::Latexmath::RawParser.restore_capture_names(::Latexmath::Unwrap.call(raw))
      end

      def native_tree(text, engine)
        envelope = ::Latexmath::Native.envelope(text, Plurimath.configuration.decimal)
        if (error = envelope["error"])
          case error.fetch("category")
          when "recursion_limit", "call_depth_limit"
            raise ::Latexmath::Engine.native_too_deep(text, error.fetch("message")) unless engine == :auto

            return ruby_tree(text)
          when "invalid_argument"
            raise ArgumentError, error.fetch("message")
          else
            raise ::Latexmath::Engine.native_parse_error(error, text, envelope["text"] || text)
          end
        end

        ::Latexmath::Engine.record(:native)
        unless envelope.fetch("text") == text
          raise ::Latexmath::ArtifactError, "the native engine changed the preprocessed text"
        end

        bound = envelope.fetch("bound")
        raw = ::Latexmath::Native.raw_tree(
          bound.fetch(::Latexmath::Configuration::TREE_CAPTURE.to_s),
        )
        ::Latexmath::RawParser.restore_capture_names(::Latexmath::Unwrap.call(raw))
      end
    end
  end
end
