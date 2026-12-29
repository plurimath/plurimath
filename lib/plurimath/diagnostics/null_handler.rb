# frozen_string_literal: true

module Plurimath
  module Diagnostics
    # Default channel handler: discards every diagnostic and log event.
    # Telemetry is opt-in — a host installs its own handler through
    # Diagnostics.channel_handler= (or with_channel_handler) to observe it.
    class NullHandler
      INSTANCE = new.freeze

      def self.instance
        INSTANCE
      end

      def emit_diagnostic(_diagnostic)
        nil
      end

      def emit_log_event(_event)
        nil
      end
    end
  end
end
