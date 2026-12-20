# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Root < BinaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "A root of a radicand with an explicit index (degree)."
        REFERENCE = "https://en.wikipedia.org/wiki/Nth_root"
        EXAMPLE = -> { new(sym("x"), sym("y")) }
        # --- end catalog documentation ---

        FUNCTION = {
          name: "root",
          first_value: "radicand",
          second_value: "index",
        }.freeze

        def to_mathml_without_math_tag(intent, options:)
          first_value = parameter_one&.to_mathml_without_math_tag(intent,
                                                                  options: options)
          second_value = parameter_two&.to_mathml_without_math_tag(intent,
                                                                   options: options)
          XmlHelper.update_nodes(
            XmlHelper.xml_element("mroot"),
            [second_value, first_value],
          )
        end

        def to_latex(options:)
          first_value = parameter_one&.to_latex(options: options)
          second_value = parameter_two&.to_latex(options: options)
          "\\sqrt[#{first_value}]{#{second_value}}"
        end

        def to_omml_without_math_tag(display_style, options:)
          attribute = { "m:val": "off" }
          rad_element = XmlHelper.xml_element("rad", namespace: "m")
          pr_element  = XmlHelper.xml_element("radPr", namespace: "m")
          pr_element << XmlHelper.xml_element("degHide", namespace: "m",
                                                         attributes: attribute)
          XmlHelper.update_nodes(
            rad_element,
            [
              pr_element,
              omml_parameter(parameter_one, display_style, tag_name: "deg",
                                                           options: options),
              omml_parameter(parameter_two, display_style, tag_name: "e",
                                                           options: options),
            ],
          )
          [rad_element]
        end

        def to_unicodemath(options:)
          first_value = parameter_one.to_unicodemath(options: options) if parameter_one
          second_value = parameter_two.to_unicodemath(options: options) if parameter_two
          "√(#{first_value}&#{second_value})"
        end

        def evaluate(evaluator)
          evaluator.power(
            evaluator.evaluate_node(parameter_two),
            evaluator.divide(1.0, evaluator.evaluate_node(parameter_one)),
          )
        end
      end
    end
  end
end
