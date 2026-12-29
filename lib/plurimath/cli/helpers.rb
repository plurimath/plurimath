# frozen_string_literal: true

module Plurimath
  class Cli < Thor
    # Shared behavior for CLI command objects (Cli::Convert, Cli::Render):
    # holds the parsed Thor +options+ and the helpers both commands need.
    module Helpers
      attr_reader :options

      def initialize(options)
        super()
        @options = options
      end

      # Resolve the raw input string from either --file-path or --input.
      def input_string
        options[:file_path] ? File.read(options[:file_path]) : options[:input]
      end

      # Report a CLI-level error diagnostic and exit non-zero. Uses exit(1)
      # rather than abort so a rescued exception is not re-printed as a
      # SystemExit cause backtrace. The default StderrHandler renders the
      # diagnostic's message to $stderr, preserving the CLI output.
      def warn_and_exit(message)
        Plurimath::Diagnostics.emit(
          code: "PLURIMATH_CLI_ERROR",
          severity: "error",
          message: message,
        )
        exit(1)
      end
    end
  end
end
