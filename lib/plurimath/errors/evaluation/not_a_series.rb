# frozen_string_literal: true

module Plurimath
  module Errors
    module Evaluation
      # PM 1011 clause 9: the non-series operand of an aggregate.
      class NotASeries < Error
        attr_reader :operand

        def initialize(operand)
          @operand = operand
          super("aggregate operand is not a series (#{operand.class})")
        end
      end
    end
  end
end
