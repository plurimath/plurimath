# frozen_string_literal: true

module Plurimath
  # Semantic units (plurimath#850): lifts a UnitsML unit expression, a
  # reported value and a measurement uncertainty into one JSON-serializable
  # record annotated with OpenMath content-dictionary references and MathML 4
  # intent names. The pinned mapping lives in
  # data/semantic-units/registry-v1.json; see docs/semantic-units.adoc.
  module SemanticUnits
    SCHEMA = "plurimath.semantic-units/1"
    REGISTRY_SCHEMA = "plurimath.semantic-units.registry/1"

    autoload :Registry, "#{__dir__}/semantic_units/registry"
    autoload :Mapper, "#{__dir__}/semantic_units/mapper"
    autoload :Mathml, "#{__dir__}/semantic_units/mathml"
    autoload :OpenmathAnnotation, "#{__dir__}/semantic_units/openmath_annotation"
    autoload :UnsupportedError, "#{__dir__}/semantic_units/unsupported_error"

    module_function

    # The pinned registry data, frozen and shareable.
    def registry
      Registry.data
    end

    # The semantic-units record of a parsed formula or node.
    #
    # +input+ is a Plurimath::Math::Formula, a Unitsml or Uncertainty node, a
    # Plurimath::Unitsml (converted with to_formula), or a String parsed as
    # +type+ (default :unitsml).
    #
    # +quantity_kind+ optionally names a UnitsDB quantity identifier or name
    # and overrides the resolved quantity kind.
    def record(input, type: nil, quantity_kind: nil)
      Mapper.record(input, type: type, quantity_kind: quantity_kind)
    end

    # The formula's MathML with the unit expression annotated with the MathML
    # 4 core property intent=":unit". Returns the unmodified MathML when the
    # formula carries no unit.
    def annotate_mathml(input, type: nil, **mathml_options)
      Mathml.annotate(input, type: type, **mathml_options)
    end

    # OpenMath XML annotations for the record's components: one OMOBJ string
    # per component (value, unit, dimension, uncertainty).
    def openmath(input, type: nil, quantity_kind: nil)
      OpenmathAnnotation.for(record(input, type: type,
                                           quantity_kind: quantity_kind))
    end
  end
end
