# frozen_string_literal: true

module Plurimath
  module Math
    # Backend registry for image rendering: a MathML document renders to an
    # image through the selected engine. The engine is `:logifos` (via the
    # optional `logifos` gem and its native library); logifos supersedes
    # the retired `lasem` gem.
    #
    # This is NOT part of the public API: reach rendering via Plurimath::Math.render
    # or Plurimath::Math::Formula#render. Renderer is the single place any
    # rendering gem (native, Opal-incompatible) is required, so the rest of
    # the library stays decoupled from them. Opal excludes the guarded
    # native requires when compiling these autoloaded backends, and every
    # backend's available? is always false under Opal.
    module Renderer
      autoload :Logifos, "#{__dir__}/renderer/logifos"

      # Output image formats accepted across all engines.
      OUTPUT_FORMATS = %i[svg].freeze

      # Keyword options forwarded to Formula#to_mathml (the serialization step).
      MATHML_OPTIONS = %i[
        intent formatter unitsml split_on_linebreak display_style
        unary_function_spacing
      ].freeze

      # Engines by name, in registration order. Values are the backend
      # modules' names, autoloaded on first use — resolving one engine must
      # not load the others (or their native stacks).
      ENGINES = {
        logifos: "Logifos",
      }.freeze

      module_function

      # Render a MathML document to a binary image string through the
      # selected engine. Raises a Plurimath::Errors rendering error
      # (UnsupportedRenderFormat, UnsupportedRenderEngine,
      # RenderingUnavailable, or RenderingFailed) on any problem.
      def render(mathml, format:, engine: :logifos, **opts)
        format = normalize_format(format)
        name = normalize_engine(engine)
        backend = backend_for(name)
        ensure_supported!(backend, format, name)
        ensure_available!(backend, name)
        backend.render(mathml, format: format, **opts)
      end

      # True when the default engine (logifos) renders here. Never raises.
      def available?
        return false if RUBY_ENGINE == "opal"

        backend_for(:logifos).available?
      end

      # The engine names that render on this runtime. Probing every engine
      # loads each backend (and tries its gem). Never raises.
      def available_engines
        return [] if RUBY_ENGINE == "opal"

        ENGINES.filter_map { |name, _| name if backend_for(name).available? }
      end

      def normalize_format(format)
        symbol = format.to_s.downcase.to_sym
        return symbol if OUTPUT_FORMATS.include?(symbol)

        raise Errors::UnsupportedRenderFormat.new(format, OUTPUT_FORMATS)
      end

      def normalize_engine(engine)
        name = engine.to_s.downcase.to_sym
        return name if ENGINES.key?(name)

        raise Errors::UnsupportedRenderEngine.new(engine, ENGINES.keys)
      end

      def backend_for(name)
        const_get(ENGINES.fetch(name))
      end

      def ensure_supported!(backend, format, _engine)
        return if backend.formats.include?(format)

        raise Errors::UnsupportedRenderFormat.new(format, backend.formats)
      end

      def ensure_available!(backend, engine)
        return if backend.available?

        raise Errors::RenderingUnavailable.new(backend.load_error, engine: engine)
      end
    end
  end
end
