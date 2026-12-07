# frozen_string_literal: true

module Plurimath
  module Math
    # A unit expression the unitsml gem cannot read, as `v` in `unitsml(v)`:
    # most often a symbol no units database knows. A ParseError, so
    # Math.parse passes it through with this message instead of the generic
    # one, and callers rescuing ParseError still catch it.
    class UnitsmlParseError < ParseError
      def initialize(unit, reason)
        @unit = unit
        @reason = reason
        super(nil, :unitsml)
      end

      def parsing_message
        <<~MESSAGE
          [plurimath] Error: The unit expression `#{@unit}` in unitsml(#{@unit}) cannot be read as UnitsML.
          [plurimath] #{@reason}
          [plurimath] A unit is a symbol the units database knows (https://github.com/unitsml/unitsdb), with an optional prefix or power, or a product or quotient of such symbols.
          [plurimath] A quantity the document defines itself (an interval, a scale division) is written as math, not inside unitsml().
        MESSAGE
      end
    end
  end
end
