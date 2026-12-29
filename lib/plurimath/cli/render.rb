# frozen_string_literal: true

module Plurimath
  class Cli < Thor
    # Standalone command object for `plurimath render`. Usable on its own:
    #   Plurimath::Cli::Render.new(options).call
    class Render
      include Helpers

      def call
        text = input_string
        warn_and_exit("missing generator argument --input or --file-input") unless text

        output_path = options[:output]
        # Parse first: a malformed formula's diagnostics outrank the engine
        # inputs' absence.
        formula = Plurimath::Math.parse(text, options[:input_format])
        Plurimath::Diagnostics.log(
          "plurimath.parse",
          level: "info",
          message: "Parsed formula",
          attributes: { "format" => options[:input_format].to_s },
        )
        unless logifos_inputs
          warn_and_exit(
            "logifos rendering needs a native library and a math font: pass " \
            "--library-path and --font, or set LOGIFOS_LIBRARY_PATH and LOGIFOS_FONT",
          )
        end
        write_render_output(
          formula.render(format: render_format(output_path), **render_options),
          output_path,
        )
      rescue Plurimath::Error => e
        warn_and_exit(e.message)
      end

      private

      def write_render_output(bytes, output_path)
        return File.binwrite(output_path, bytes) if output_path

        $stdout.binmode
        $stdout.write(bytes)
      end

      # Resolve the output image format. The --output extension is authoritative
      # for a file (so `-o x.png` always writes PNG); --format applies when there
      # is no usable extension (stdout, or an extensionless --output); otherwise
      # svg. Math::Renderer validates the result and raises
      # Errors::UnsupportedRenderFormat on an unsupported value.
      def render_format(output_path)
        extension = File.extname(output_path.to_s).delete_prefix(".")
        return extension.downcase.to_sym unless extension.empty?

        explicit = options[:format]
        return explicit.to_s.downcase.to_sym if explicit && !explicit.to_s.strip.empty?

        :svg
      end

      # The logifos engine's required inputs: the CLI options, else the
      # environment. nil when either is absent — the caller exits with the
      # guidance instead of crashing inside the engine.
      def logifos_inputs
        library = options[:library_path] || ENV.fetch("LOGIFOS_LIBRARY_PATH", nil)
        font = options[:font] || ENV.fetch("LOGIFOS_FONT", nil)
        return nil unless library && font

        require "logifos"
        { library_path: library,
          fonts: [Logifos::NativeRuntime.font(id: "logifos", bytes: File.binread(font))] }
      end

      # Keyword options forwarded to Formula#render. --display-style is
      # passed only when given, so the formula's own display style is honored
      # by default.
      def render_options
        opts = {}
        opts[:display_style] = options[:display_style] unless options[:display_style].nil?
        opts[:split_on_linebreak] = options[:split_on_linebreak] unless options[:split_on_linebreak].nil?
        opts.merge(logifos_inputs || {})
      end
    end
  end
end
