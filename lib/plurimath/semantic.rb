# frozen_string_literal: true

module Plurimath
  # Semantic equivalence and canonicalization over the Plurimath model.
  #
  # `equivalent?` decides whether two formulas mean the same thing under a
  # declared Profile; `canonical_form` returns the deterministic canonical
  # text of one formula; `diff` explains differences in structured form.
  #
  # Only the normalizations a profile declares are applied: no simplification,
  # no arithmetic rewrite, no hidden algebra. See docs/semantic-equivalence.adoc.
  module Semantic
    autoload :Diff, "plurimath/semantic/diff"
    autoload :Difference, "plurimath/semantic/diff"
    autoload :Equivalence, "plurimath/semantic/equivalence"
    autoload :Input, "plurimath/semantic/input"
    autoload :ModelReader, "plurimath/semantic/model_reader"
    autoload :Operators, "plurimath/semantic/operators"
    autoload :Profile, "plurimath/semantic/profile"
    autoload :SemanticBuilder, "plurimath/semantic/semantic_builder"
    autoload :Structure, "plurimath/semantic/structure"
    autoload :Term, "plurimath/semantic/term"
    autoload :Units, "plurimath/semantic/units"

    module_function

    def equivalent?(left, right, profile: :structural)
      Equivalence.equivalent?(left, right, profile: profile)
    end

    def canonical_form(value, profile: :structural)
      Equivalence.canonical_form(value, profile: profile)
    end

    def canonical_term(value, profile: :structural)
      Equivalence.canonical_term(value, profile: profile)
    end

    def diff(left, right, profile: :structural)
      Equivalence.diff(left, right, profile: profile)
    end
  end
end
