# frozen_string_literal: true

module Plurimath
  class Metamath
    # One Metamath theorem ($p) or assertion axiom ($a with the |- typecode):
    # its label, statement formula, frame hypotheses, disjoint-variable
    # conditions and opaque proof text.
    class Theorem < Math::Core
      node_fields :statement, :hypotheses,
                  collections: %i[hypotheses],
                  scalars: { label: :string, typecode: :string, proof: :string },
                  symbols: %i[kind],
                  values: %i[tokens disjoint]

      def initialize(label = nil, options = {})
        super()
        @label = label
        @kind = options.fetch(:kind, :theorem).to_sym
        @typecode = options.fetch(:typecode, "|-")
        @tokens = Array(options[:tokens])
        @statement = options[:statement]
        @hypotheses = Array(options[:hypotheses])
        @disjoint = Array(options[:disjoint])
        @proof = options[:proof]
      end

      def ==(other)
        other.is_a?(self.class) &&
          other.label == label && other.kind == kind &&
          other.typecode == typecode && other.tokens == tokens &&
          other.statement == statement &&
          other.hypotheses == hypotheses && other.disjoint == disjoint &&
          other.proof == proof
      end

      def essential_hypotheses
        hypotheses.reject(&:floating?)
      end

      # Presentation: essential hypotheses as premises, then the assertion
      # under a ⊢ when its typecode is |-.
      def display_formula
        tokens = []
        essential_hypotheses.each_with_index do |hypothesis, index|
          tokens << Math::Symbols::Comma.new if index.positive?
          tokens.concat(node_tokens(hypothesis.formula))
        end
        tokens << Math::Symbols::Vdash.new if typecode == "|-"
        tokens.concat(node_tokens(statement))
        Math::Formula.new(tokens)
      end

      def to_mathml_without_math_tag(intent = false, options: {})
        display_formula.to_mathml_without_math_tag(intent, options: options)
      end

      def to_latex(options: {})
        display_formula.to_latex(options: options)
      end

      def to_asciimath(options: {})
        display_formula.to_asciimath(options: options)
      end

      def to_unicodemath(options: {})
        display_formula.to_unicodemath(options: options)
      end

      def to_html(options: {})
        display_formula.to_html(options: options)
      end

      def to_omml_without_math_tag(display_style = true, options: {})
        display_formula.to_omml_without_math_tag(display_style, options: options)
      end

      private

      def node_tokens(node)
        return [] unless node

        node.is_a?(Math::Formula) ? node.value : [node]
      end
    end
  end
end
