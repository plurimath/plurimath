# frozen_string_literal: true

module Plurimath
  class Lean
    # One Lean binder group, such as `(a b : Nat)`, `{α : Type}`,
    # `{{x : T}}`, `[inst : Add α]` or a bare `x : Nat` after ∀.
    class Binder < Math::Core
      node_fields :type, values: %i[names], symbols: %i[bracket]

      BRACKETS = Plurimath.shareable(%i[explicit implicit strict_implicit instance bare].freeze)
      PARENS = Plurimath.shareable({
        explicit: [Math::Symbols::Paren::Lround, Math::Symbols::Paren::Rround],
        implicit: [Math::Symbols::Paren::Lcurly, Math::Symbols::Paren::Rcurly],
        strict_implicit: [Math::Symbols::Paren::Lcurly, Math::Symbols::Paren::Rcurly],
        instance: [Math::Symbols::Paren::Lsquare, Math::Symbols::Paren::Rsquare],
      }.freeze)

      def initialize(bracket = :explicit, names = [], type = nil)
        super()
        bracket = bracket&.to_sym
        @bracket = BRACKETS.include?(bracket) ? bracket : :explicit
        @names = Array(names)
        @type = type
      end

      def ==(other)
        other.is_a?(self.class) &&
          other.bracket == bracket &&
          other.names == names &&
          other.type == type
      end

      # The binder's contribution to a display Formula (MathML, LaTeX, and
      # the other presentation targets): the names, the colon and the type,
      # wrapped in the group's brackets except for a bare ∀ binder.
      def display_tokens
        content = names.map { |name| Math::Symbols::Symbol.new(name) }
        content << Math::Symbols::Mathcolon.new if names.any? && type
        content.concat(type_tokens)
        return content if bracket == :bare

        open_class, close_class = PARENS.fetch(bracket)
        [Math::Function::Fenced.new(open_class.new, content, close_class.new)]
      end

      def type_tokens
        return [] unless type

        type.is_a?(Math::Formula) ? type.value : [type]
      end
    end
  end
end
