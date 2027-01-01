# frozen_string_literal: true

module Plurimath
  class Lean
    # One Lean declaration statement: theorem, lemma, def, abbrev or example.
    # +statement+ is the type/formula expression (a Formula); +definition+ is
    # a def/abbrev body only when it parsed as an expression; +body+ keeps the
    # original proof or definition body text, opaque to this layer.
    class Statement < Math::Core
      node_fields :statement, :definition, :binders,
                  collections: %i[binders],
                  scalars: { name: :string, body: :string,
                             namespace: :string },
                  symbols: %i[kind],
                  values: %i[imports]

      KINDS = Plurimath.shareable(%i[theorem lemma def abbrev example].freeze)

      def initialize(kind = :theorem, name = nil, binders = [], statement = nil,
                     options = {})
        super()
        kind = (kind || :theorem).to_sym
        @kind = KINDS.include?(kind) ? kind : :theorem
        @name = name
        @binders = Array(binders)
        @statement = statement
        @definition = options[:definition]
        @body = options[:body]
        @imports = Array(options[:imports])
        @namespace = options[:namespace]
      end

      def ==(other)
        other.is_a?(self.class) &&
          other.kind == kind && other.name == name &&
          other.binders == binders && other.statement == statement &&
          other.definition == definition && other.body == body &&
          other.imports == imports && other.namespace == namespace
      end

      # The presentation of the declaration: its binders as a ∀ prefix over
      # the type expression, or for a definition whose body parsed, the
      # equation `name arguments = body` under the same binders.
      def display_formula
        body_formula = display_body
        return body_formula if binders.empty?

        Quantifier.new(:forall, binders, body_formula).display_formula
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

      def display_body
        return equation_formula if definition && name

        Math::Formula.new(node_tokens(statement))
      end

      def equation_formula
        tokens = [Math::Symbols::Symbol.new(name)]
        binders.each do |binder|
          binder.names.each { |var| tokens << Math::Symbols::Symbol.new(var) }
        end
        tokens << Math::Symbols::Equal.new
        tokens.concat(node_tokens(definition))
        Math::Formula.new(tokens)
      end

      def node_tokens(node)
        return [] unless node

        node.is_a?(Math::Formula) ? node.value : [node]
      end
    end
  end
end
