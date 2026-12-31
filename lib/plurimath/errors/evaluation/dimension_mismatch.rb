# frozen_string_literal: true

module Plurimath
  module Errors
    module Evaluation
      # PM 1009 / PM 1011 clause 9: two operands of different dimensions.
      # Carries both dimension vectors.
      class DimensionMismatch < Error
        attr_reader :expected, :got

        def initialize(expected:, got:)
          @expected = expected
          @got = got
          super("dimension mismatch: expected #{expected.inspect}, got #{got.inspect}")
        end
      end
    end
  end
end
