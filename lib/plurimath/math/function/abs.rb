# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Abs < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "The absolute value of an expression."
        REFERENCE = "https://en.wikipedia.org/wiki/Absolute_value"
        EXAMPLE = -> { new(sym("x")) }
        # --- end catalog documentation ---

        node_fields :parameter_one, scalars: { hide_function_name: :boolean,
                                               open_paren: :boolean,
                                               close_paren: :boolean }

        def to_mathml_without_math_tag(intent, options:)
          first_value = mathml_value(intent, options: options)
          first_value&.insert(0, XmlHelper.xml_element("mo") << "|") unless open_paren
          first_value << (XmlHelper.xml_element("mo") << "|") unless close_paren
          mrow = XmlHelper.update_nodes(xml_element("mrow"), first_value)
          intentify(mrow, intent, func_name: :abs,
                                  intent_name: intent_names[:name])
        end

        def to_omml_without_math_tag(display_style, options:)
          Array(
            md_tag << omml_parameter(parameter_one, display_style,
                                     tag_name: "e", options: options),
          )
        end

        def line_breaking(obj)
          parameter_one.line_breaking(obj)
          if obj.value_exist?
            ceil_object = self.class.new(Utility.filter_values(obj.value))
            ceil_object.open_paren = true
            ceil_object.close_paren = false
            obj.update(ceil_object)
            self.close_paren = true
            self.open_paren = false unless open_paren
          end
        end

        def to_unicodemath(options:)
          "⒜#{unicodemath_parens(parameter_one, options: options)}"
        end

        def evaluate(evaluator)
          evaluator.evaluate_node(parameter_one).abs
        end

        def intent_names
          { name: "absolute-value" }
        end

        protected

        def md_tag
          attribute = { "m:val": "|" }
          sepchr_attr = { "m:val": "" }
          # ECMA-376 CT_DPr is a sequence: begChr?, sepChr?, endChr?, grow?,
          # shp?, ctrlPr?.
          mdpr = XmlHelper.xml_element("dPr", namespace: "m")
          unless open_paren
            mdpr << xml_element("begChr", namespace: "m",
                                          attributes: attribute)
          end
          mdpr << xml_element("sepChr", namespace: "m", attributes: sepchr_attr)
          unless close_paren
            mdpr << xml_element("endChr", namespace: "m",
                                          attributes: attribute)
          end
          mdpr << xml_element("grow", namespace: "m")
          mdpr << XmlHelper.pr_element("ctrl", namespace: "m")
          xml_element("d", namespace: "m") << mdpr
        end
      end
    end
  end
end
