# frozen_string_literal: true

module Plurimath
  module Errors
    # Raised when an external accessibility engine ran but failed (non-zero
    # exit status or no output).
    class AccessibilityEngineFailed < Plurimath::Error
      attr_reader :engine, :status, :stderr, :reason

      def initialize(engine = :mathcat, status: nil, stderr: nil, reason: nil)
        @engine = engine.to_s
        @status = status
        @stderr = stderr
        @reason = reason
        super(message)
      end

      def message
        detail = @reason || "exit status #{@status.inspect}"
        tail = @stderr.to_s.strip
        tail = " (stderr: #{tail})" unless tail.empty?
        "[plurimath] Accessibility engine #{@engine.inspect} failed: " \
          "#{detail}#{tail}."
      end
    end
  end
end
