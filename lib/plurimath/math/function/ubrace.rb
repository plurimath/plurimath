# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Ubrace < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "An underbrace spanning an expression."
        REFERENCE = "https://developer.mozilla.org/en-US/docs/Web/MathML/Reference/Element/munder"
        EXAMPLE = -> { new(sym("x")) }
        # --- end catalog documentation ---

        node_fields :parameter_one, scalars: { hide_function_name: :boolean },
                                    hashes: %i[attributes]

        def initialize(parameter_one = nil, attributes = {})
          super(parameter_one)
          @attributes = attributes
        end

        def to_asciimath(options:)
          first_value = "(#{parameter_one.to_asciimath(options: options)})" if parameter_one
          "ubrace#{first_value}"
        end

        def to_latex(options:)
          first_value = "{#{parameter_one.to_latex(options: options)}}" if parameter_one
          "\\underbrace#{first_value}"
        end

        def to_mathml_without_math_tag(intent, options:)
          mo_tag = xml_element("mo") << "&#x23df;"
          return mo_tag unless parameter_one

          over_tag = xml_element("munder")
          over_tag.set_attr(attributes) if attributes && !attributes.empty?
          XmlHelper.update_nodes(
            over_tag,
            [
              parameter_one.to_mathml_without_math_tag(intent,
                                                       options: options),
              mo_tag,
            ],
          )
        end

        def tag_name
          "underover"
        end

        def omml_tag_name
          "undOvr"
        end

        def validate_function_formula
          false
        end

        def to_omml_without_math_tag(_display_style, options:)
          return r_element("⏟", rpr_tag: false) unless parameter_one

          symbol = Symbols::Symbol.new("⏟")
          Underset.new(symbol, parameter_one).to_omml_without_math_tag(true,
                                                                       options: options)
        end

        def to_unicodemath(options:)
          first_value = "(#{parameter_one&.to_unicodemath(options: options)})" if parameter_one
          "⏟#{first_value}"
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          obj.update(Utility.filter_values(obj.value)) if obj.value_exist?
        end
      end

      Underbrace = Ubrace
    end
  end
end
