# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # A parsed Lean 4 declaration or bare proposition in the supported
    # statement subset. The textual components (+kind+, +name+, +binders+,
    # +conclusion+, proof style) are kept as text-level structure; the
    # normalized +structure+ is the StatementShape shared with the informal
    # side:
    #
    # * declaration variable binders become ∀ quantifier binders;
    # * declaration binders whose type is proposition-like become
    #   assumptions (hypotheses);
    # * a conclusion starting with ∀/∃ contributes quantifier binders, a
    #   top-level → chain contributes antecedents (assumptions) and top-level
    #   ∧ splits the claims.
    class LeanStatement
      PROPOSITION_TOKENS =
        (TokenNormalizer::CONNECTIVE_OPS - ["→"]).freeze

      # One declaration binder group. +bracket+ is :explicit, :implicit or
      # :strict_implicit; +role+ is :variable or :hypothesis (a binder whose
      # type contains a relation or logical connective other than →).
      class Binder
        attr_reader :bracket, :names, :type, :type_tokens, :role

        def initialize(bracket:, names:, type:, type_tokens:, role:)
          @bracket = bracket
          @names = Array(names).freeze
          @type = type.to_s.freeze
          @type_tokens = Array(type_tokens).freeze
          @role = role
          freeze
        end

        def hypothesis?
          role == :hypothesis
        end

        def to_h
          {
            "bracket" => bracket.to_s,
            "names" => names,
            "type" => type,
            "type_tokens" => type_tokens,
            "role" => role.to_s,
          }
        end
      end

      attr_reader :kind, :name, :binders, :conclusion, :proof_style,
                  :proof_present, :source, :conclusion_tokens, :structure

      # rubocop:disable-next Metrics/ParameterLists
      def initialize(kind:, conclusion:, name: nil, binders: [],
                     proof_style: nil, proof_present: false, source: nil)
        @kind = kind.to_sym
        @name = name
        @binders = Array(binders).freeze
        @conclusion = conclusion.to_s.freeze
        @proof_style = proof_style
        @proof_present = proof_present
        @source = source
        @conclusion_tokens =
          TokenNormalizer.normalize(@conclusion, style: :lean)
        conclusion_shape = StatementShape.from_tokens(@conclusion_tokens)
        @structure = build_structure(conclusion_shape)
        freeze
      end

      def valid_structure?
        structure.valid?
      end

      def hypothesis_binders
        binders.select(&:hypothesis?)
      end

      def variable_binders
        binders.reject(&:hypothesis?)
      end

      def to_h
        {
          "kind" => kind.to_s,
          "name" => name,
          "binders" => binders.map(&:to_h),
          "conclusion" => conclusion,
          "conclusion_tokens" => conclusion_tokens,
          "structure" => structure.to_h,
          "proof" => { "present" => proof_present, "style" => proof_style },
        }
      end

      private

      def build_structure(conclusion_shape)
        declaration_binders = []
        hypothesis_assumptions = []
        binders.each do |binder|
          if binder.hypothesis?
            hypothesis_assumptions << binder.type_tokens
          else
            declaration_binders << StatementShape::Binder.new(
              kind: :forall, names: binder.names,
              type_tokens: binder.type_tokens
            )
          end
        end
        StatementShape.combine(
          binders: declaration_binders + conclusion_shape.binders,
          assumptions: hypothesis_assumptions + conclusion_shape.assumptions,
          claims: conclusion_shape.claims,
          issues: conclusion_shape.issues,
        )
      end
    end
  end
end
