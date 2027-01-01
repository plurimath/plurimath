# frozen_string_literal: true

module Plurimath
  module Errors
    # Raised for an unknown accessibility engine name.
    class UnsupportedAccessibilityEngine < Plurimath::Error
      attr_reader :engine, :known

      def initialize(engine, known)
        @engine = engine
        @known = known.map(&:inspect).join(", ")
        super(message)
      end

      def message
        "[plurimath] Unsupported accessibility engine #{@engine.inspect}. " \
          "Known engines are: #{@known}."
      end
    end
  end
end
