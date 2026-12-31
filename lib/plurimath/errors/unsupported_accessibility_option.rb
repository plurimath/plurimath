# frozen_string_literal: true

module Plurimath
  module Errors
    # Raised for an unsupported speech style or braille code value, or an
    # accessibility option the selected engine does not support.
    class UnsupportedAccessibilityOption < Plurimath::Error
      attr_reader :option, :value, :supported

      def initialize(option, value, supported)
        @option = option
        @value = value
        @supported = supported.map(&:inspect).join(", ")
        super(message)
      end

      def message
        "[plurimath] Unsupported accessibility #{@option} #{@value.inspect}. " \
          "Supported values are: #{@supported}."
      end
    end
  end
end
