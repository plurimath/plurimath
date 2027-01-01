# frozen_string_literal: true

module Plurimath
  module Errors
    # Raised when an external accessibility engine (MathCAT) was requested
    # explicitly (engine: :mathcat) but its executable is not available on
    # this runtime. Use engine: :auto to fall back to the local generator, or
    # engine: :local for a deterministic local result.
    class AccessibilityEngineUnavailable < Plurimath::Error
      attr_reader :engine, :executable

      def initialize(engine = :mathcat, executable: nil)
        @engine = engine.to_s
        @executable = executable
        super(message)
      end

      def message
        "[plurimath] Accessibility engine #{@engine.inspect} is unavailable: " \
          "executable #{@executable.inspect} was not found. Install " \
          "MathCAT (or pass a command: wrapper), set PLURIMATH_MATHCAT, " \
          "use engine: :auto to fall back to the local generator, or use " \
          "engine: :local."
      end
    end
  end
end
