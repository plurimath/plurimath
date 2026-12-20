# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Ul < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "An underline beneath an expression."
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
          "underline#{first_value}"
        end

        def to_latex(options:)
          first_value = "{#{parameter_one.to_latex(options: options)}}" if parameter_one
          "\\underline#{first_value}"
        end

        def to_mathml_without_math_tag(intent, options:)
          mo_tag = xml_element("mo") << "&#x332;"
          return mo_tag unless parameter_one

          munder_tag = xml_element("munder")
          munder_tag.set_attr(attributes) if attributes && !attributes.empty?
          XmlHelper.update_nodes(
            munder_tag,
            [
              parameter_one&.to_mathml_without_math_tag(intent,
                                                        options: options),
              mo_tag,
            ],
          )
        end

        def to_omml_without_math_tag(display_style, options:)
          return r_element("&#x332;", rpr_tag: false) unless parameter_one

          if attributes && attributes[:accentunder]
            groupchr_tag(display_style, options: options)
          else
            symbol = Symbols::Symbol.new("&#x332;")
            Underset.new(symbol, parameter_one).to_omml_without_math_tag(true,
                                                                         options: options)
          end
        end

        def to_unicodemath(options:)
          "▁#{unicodemath_parens(parameter_one, options: options)}"
        end

        def class_name
          "underline"
        end

        def swap_class
          Bar.new(parameter_one, attributes)
        end

        def accent_char
          "\u203E"
        end

        protected

        def groupchr_tag(display_style, options:)
          groupchr = XmlHelper.xml_element("groupChr", namespace: "m")
          groupchrpr = XmlHelper.xml_element("groupChrPr", namespace: "m")
          chr = XmlHelper.xml_element("chr", namespace: "m",
                                             attributes: { "m:val": "_" })
          pos = XmlHelper.xml_element("pos", namespace: "m",
                                             attributes: { "m:val": "bot" })
          XmlHelper.update_nodes(groupchrpr, [chr, pos])
          XmlHelper.update_nodes(
            groupchr,
            [
              groupchrpr,
              omml_parameter(parameter_one, display_style, tag_name: "e",
                                                           namespace: "m", options: options),
            ],
          )
        end
      end

      Underline = Ul
    end
  end
end
