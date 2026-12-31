# frozen_string_literal: true

module Plurimath
  module Semantic
    # Resolves the operands accepted by the equivalence API:
    #
    # * a parsed formula (Plurimath::Math::Formula, or any model node, which
    #   is wrapped in a Formula);
    # * a `[text, notation]` pair, parsed through Plurimath::Math.parse with
    #   the notation name (e.g. `["a+b", :asciimath]`).
    #
    # A bare String is refused: its notation would be a guess.
    module Input
      module_function

      def resolve(value)
        case value
        when Math::Formula then value
        when Math::Core then Math::Formula.new([value])
        when ::Array then parse_pair(value)
        else raise ArgumentError, invalid_message(value)
        end
      end

      def parse_pair(pair)
        text, notation = pair
        unless pair.length == 2 && text.is_a?(String) &&
            (notation.is_a?(Symbol) || notation.is_a?(String))
          raise ArgumentError,
                "expected a [text, notation] pair, e.g. " \
                '["a+b", :asciimath]; got ' + pair.inspect
        end
        Math.parse(text, notation.to_sym)
      end

      def invalid_message(value)
        "expected a Plurimath::Math::Formula, a model node, or a " \
          "[text, notation] pair; got #{value.class}"
      end
    end
  end
end
