# frozen_string_literal: true

module Plurimath
  module Semantic
    # The public semantic-equivalence and canonicalization API.
    #
    #   eq = Plurimath::Semantic::Equivalence.new(profile: :ac)
    #   eq.equivalent?(formula_a, formula_b)   # => true / false
    #   eq.canonical_form(formula_a)           # => canonical String
    #   eq.canonical_term(formula_a)           # => structured Term
    #   eq.diff(formula_a, formula_b)          # => structured Diff
    #
    # Operands may be parsed formulas or `[text, notation]` pairs (see
    # Input). The class methods resolve the profile per call:
    #
    #   Plurimath::Semantic::Equivalence.canonical_form(["a+b", :asciimath],
    #                                                  profile: :ac)
    #
    # The same calls are available as module functions on
    # Plurimath::Semantic.
    class Equivalence
      attr_reader :profile

      def initialize(profile: :structural)
        @profile = Profile.resolve(profile)
      end

      # The canonical Term of +value+.
      def canonical_term(value)
        formula = Input.resolve(value)
        if @profile.semantic?
          SemanticBuilder.new(@profile).call(formula)
        else
          Structure.new.call(formula)
        end
      end

      # The canonical textual form of +value+.
      def canonical_form(value)
        canonical_term(value).canonical
      end

      # True when +left+ and +right+ have the same canonical term under the
      # profile.
      def equivalent?(left, right)
        canonical_term(left) == canonical_term(right)
      end

      # A structured semantic diff of +left+ and +right+ under the profile.
      def diff(left, right)
        Diff.new(left: canonical_term(left), right: canonical_term(right),
                 profile: @profile)
      end

      class << self
        def equivalent?(left, right, profile: :structural)
          new(profile: profile).equivalent?(left, right)
        end

        def canonical_form(value, profile: :structural)
          new(profile: profile).canonical_form(value)
        end

        def canonical_term(value, profile: :structural)
          new(profile: profile).canonical_term(value)
        end

        def diff(left, right, profile: :structural)
          new(profile: profile).diff(left, right)
        end
      end
    end
  end
end
