# frozen_string_literal: true

module Plurimath
  class Metamath
    # One hypothesis in a theorem's frame: a floating hypothesis ($f) types a
    # variable, and an essential hypothesis ($e) is an assumption formula.
    class Hypothesis < Math::Core
      node_fields :formula,
                  scalars: { typecode: :string, variable: :string },
                  symbols: %i[kind],
                  values: %i[tokens]

      KINDS = Plurimath.shareable(%i[floating essential].freeze)

      def initialize(kind = :essential, options = {})
        super()
        kind = (kind || :essential).to_sym
        @kind = KINDS.include?(kind) ? kind : :essential
        @typecode = options[:typecode]
        @variable = options[:variable]
        @tokens = Array(options[:tokens])
        @formula = options[:formula]
      end

      def ==(other)
        other.is_a?(self.class) &&
          other.kind == kind && other.typecode == typecode &&
          other.variable == variable && other.tokens == tokens &&
          other.formula == formula
      end

      def floating?
        kind == :floating
      end
    end
  end
end
