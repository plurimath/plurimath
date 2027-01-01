# frozen_string_literal: true

module Plurimath
  class Lean
    # A quantified expression: ∀/∃/fun over one or more binder groups. The
    # statement writers render it as ∀ binders, body (λ binders ↦ body for a
    # lambda), and the OpenMath writer encodes it as an OMBIND over quant1
    # or fns1.
    class Quantifier < Math::Core
      node_fields :body, :binders, collections: %i[binders], symbols: %i[kind]

      KINDS = Plurimath.shareable(%i[forall exists lambda].freeze)

      def initialize(kind = :forall, binders = [], body = nil)
        super()
        kind = kind&.to_sym
        @kind = KINDS.include?(kind) ? kind : :forall
        @binders = Array(binders)
        @body = body
      end

      def ==(other)
        other.is_a?(self.class) &&
          other.kind == kind &&
          other.binders == binders &&
          other.body == body
      end

      def display_formula
        tokens = [symbol_token]
        binders.each { |binder| tokens.concat(binder.display_tokens) }
        tokens << separator_token
        tokens.concat(body_tokens)
        Math::Formula.new(tokens)
      end

      def body_tokens
        return [] unless body

        body.is_a?(Math::Formula) ? body.value : [body]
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

      def symbol_token
        case kind
        when :exists then Math::Symbols::Exi.new
        when :lambda then Math::Symbols::Lambda.new
        else Math::Symbols::Aa.new
        end
      end

      def separator_token
        kind == :lambda ? Math::Symbols::Mapsto.new : Math::Symbols::Comma.new
      end
    end
  end
end
