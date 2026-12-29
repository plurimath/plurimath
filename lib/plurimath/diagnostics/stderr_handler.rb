# frozen_string_literal: true

module Plurimath
  module Diagnostics
    # Default diagnostic handler: renders each diagnostic's message to
    # $stderr, preserving Plurimath's historical warning output. Log events
    # are discarded (telemetry goes through the channel logger's NullHandler).
    # A host replaces it with a text/JSON/SARIF renderer through
    # Diagnostics.handler= (or with_handler).
    class StderrHandler
      INSTANCE = new.freeze

      def self.instance
        INSTANCE
      end

      def emit_diagnostic(diagnostic)
        message = diagnostic.message.to_s
        message = "#{message}\n" unless message.end_with?("\n")
        Warning.warn(message)
        nil
      end

      def emit_log_event(_event)
        nil
      end
    end
  end
end
