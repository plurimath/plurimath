# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Tilde < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "A tilde accent over an expression."
        REFERENCE = "https://developer.mozilla.org/en-US/docs/Web/MathML/Reference/Element/mover"
        EXAMPLE = -> { new(sym("x")) }
        # --- end catalog documentation ---

        node_fields :parameter_one, scalars: { hide_function_name: :boolean },
                                    hashes: %i[attributes]

        def initialize(parameter_one = nil, attributes = {})
          super(parameter_one)
          @attributes = attributes
        end

        def to_mathml_without_math_tag(intent, options:)
          mover = xml_element("mover")
          mover[:accent] = attributes[:accent] if attributes&.dig(:accent)
          if parameter_one
            second_value = parameter_one.to_mathml_without_math_tag(intent,
                                                                    options: options)
          end
          XmlHelper.update_nodes(mover, [second_value, xml_element("mo") << "~"])
        end

        def to_omml_without_math_tag(display_style, options:)
          return r_element("~", rpr_tag: false) unless parameter_one

          if attributes && attributes[:accent]
            acc_tag(display_style, options: options)
          else
            symbol = Symbols::Symbol.new("~")
            Overset.new(symbol, parameter_one).to_omml_without_math_tag(true,
                                                                        options: options)
          end
        end

        def validate_function_formula
          false
        end

        def to_unicodemath(options:)
          "#{unicodemath_parens(parameter_one, options: options)}̃"
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          obj.update(Utility.filter_values(obj.value)) if obj.value_exist?
        end

        def accent_char
          "˜"
        end

        protected

        def acc_tag(display_style, options:)
          acc_tag    = XmlHelper.xml_element("acc", namespace: "m")
          acc_pr_tag = XmlHelper.xml_element("accPr", namespace: "m")
          acc_pr_tag << XmlHelper.xml_element("chr", namespace: "m",
                                                     attributes: { "m:val": "˜" })
          XmlHelper.update_nodes(
            acc_tag,
            [
              acc_pr_tag,
              omml_parameter(parameter_one, display_style, tag_name: "e",
                                                           options: options),
            ],
          )
          [acc_tag]
        end
      end
    end
  end
end
