# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Bar < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "An overbar (vinculum) over an expression."
        REFERENCE = "https://developer.mozilla.org/en-US/docs/Web/MathML/Reference/Element/mover"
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
          "bar#{first_value}"
        end

        def to_latex(options:)
          first_value = "{#{parameter_one.to_latex(options: options)}}" if parameter_one
          "\\overline#{first_value}"
        end

        def to_mathml_without_math_tag(intent, options:)
          mo_tag = XmlHelper.xml_element("mo") << "&#xaf;"
          return mo_tag unless parameter_one

          mover_tag = XmlHelper.xml_element("mover")
          mover_tag.set_attr(attributes) if attributes && !attributes.empty?
          XmlHelper.update_nodes(
            mover_tag,
            [
              parameter_one&.to_mathml_without_math_tag(intent,
                                                        options: options),
              mo_tag,
            ],
          )
        end

        def to_omml_without_math_tag(display_style, options:)
          return r_element("&#xaf;", rpr_tag: false) unless parameter_one

          if attributes && attributes[:accent]
            acc_tag(display_style,
                    options: options)
          else
            bar_tag(
              display_style, options: options
            )
          end
        end

        def swap_class
          Ul.new(parameter_one, attributes)
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          obj.update(Utility.filter_values(obj.value)) if obj.value_exist?
        end

        def to_unicodemath(options:)
          "#{unicodemath_parens(parameter_one, options: options)}̅"
        end

        protected

        def acc_tag(display_style, options:)
          acc = XmlHelper.xml_element("acc", namespace: "m")
          chr = XmlHelper.xml_element("chr", namespace: "m",
                                             attributes: { "m:val": "‾" })
          acc_pr = (XmlHelper.xml_element("accPr", namespace: "m") << chr)
          XmlHelper.update_nodes(
            acc,
            [
              acc_pr,
              omml_parameter(parameter_one, display_style, tag_name: "e",
                                                           options: options),
            ],
          )
          [acc]
        end

        def bar_tag(display_style, options:)
          bar = XmlHelper.xml_element("bar", namespace: "m")
          XmlHelper.update_nodes(
            bar,
            [
              bar_pr,
              omml_parameter(parameter_one, display_style, tag_name: "e",
                                                           namespace: "m", options: options),
            ],
          )
          [bar]
        end

        def bar_pr
          attrs = { "m:val": "top" }
          barpr = XmlHelper.xml_element("barPr", namespace: "m")
          pos   = XmlHelper.xml_element("pos", namespace: "m", attributes: attrs)
          ctrlp = XmlHelper.pr_element("ctrl", true, namespace: "m")
          XmlHelper.update_nodes(barpr, [pos, ctrlp])
        end
      end

      Overline = Bar
    end
  end
end
