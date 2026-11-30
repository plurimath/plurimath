# frozen_string_literal: true

require "thor"
require_relative "../plurimath"
require_relative "cli/helpers"
require_relative "cli/convert"
require_relative "cli/render"

module Plurimath
  # Thor entry point. Declares each command's options and delegates to an
  # independent, standalone command object (Cli::Convert / Cli::Render) that can
  # also be used directly: `Plurimath::Cli::Render.new(options).call`.
  class Cli < Thor
    desc "convert", "Convert between math formats"

    option :input,
           aliases: "-i",
           desc: "Input value should be in quoted string"

    option :input_format,
           aliases: "-f",
           default: "asciimath",
           desc: "Input format: #{Plurimath::Math::VALID_TYPES.keys.sort.join(', ')} (default: asciimath)"

    option :file_path,
           aliases: "-p",
           desc: "Reads input from a file instead of the command line input. Use this for larger inputs or when input contains special characters.",
           force: :boolean

    option :output_format,
           aliases: "-t",
           default: "mathml",
           desc: "Output format: #{(Plurimath::Math::VALID_TYPES.keys - Plurimath::Math::INPUT_ONLY_TYPES).sort.join(', ')} " \
                 "(default: mathml)"

    option :math_rendering,
           aliases: "-m",
           force: :boolean,
           default: "false",
           desc: "Render converted equation as math zone display tree, Boolean only"

    option :display_style,
           aliases: "-d",
           desc: "DisplayStyle is only supported for OMML and MathML conversion, Boolean only",
           force: :boolean

    option :split_on_linebreak,
           aliases: "-s",
           desc: "Splits only MathML and OMML equations into multiple equations, Boolean only",
           force: :boolean

    option :xml_engine,
           aliases: "-e",
           default: "ox",
           desc: "XML engine to use for parsing and rendering (ox, oga or leptris)"

    option :openmath_version,
           type: :numeric,
           desc: "OpenMath version (2 or 3) for the openmath and content_mathml formats, input and output (default: 2)"

    def convert
      Convert.new(options).call
    end

    desc "render", "Render math to an SVG image via the optional logifos engine"

    option :input,
           aliases: "-i",
           desc: "Input value should be in quoted string"

    option :input_format,
           aliases: "-f",
           default: "asciimath",
           desc: "Input format: #{Plurimath::Math::VALID_TYPES.keys.sort.join(', ')} (default: asciimath)"

    option :file_path,
           aliases: "-p",
           desc: "Reads input from a file instead of the command line input. Use this for larger inputs or when input contains special characters.",
           force: :boolean

    option :output,
           aliases: "-o",
           desc: "Output file path; the image format is taken from its extension (.svg). When omitted, the rendered bytes are written to stdout."

    option :format,
           aliases: "-r",
           desc: "Image format (svg). Used for stdout or when --output has no usable extension; a file's extension takes precedence. Defaults to svg."

    option :display_style,
           aliases: "-d",
           desc: "DisplayStyle, Boolean only. Defaults to the parsed formula's display style.",
           force: :boolean

    option :split_on_linebreak,
           aliases: "-s",
           desc: "Splits into multiple equations. Note: logifos renders a single MathML document.",
           force: :boolean

    option :library_path,
           desc: "Path to the logifos native library. Defaults to LOGIFOS_LIBRARY_PATH."

    option :font,
           desc: "Path to a math font file the engine renders with. Defaults to LOGIFOS_FONT."

    option :xml_engine,
           aliases: "-e",
           default: "ox",
           desc: "XML engine to use for parsing and rendering (ox, oga or leptris)"

    def render
      Render.new(options).call
    end
  end
end
