# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Oint < TernaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "The contour integral of a function along a closed path."
        REFERENCE = "https://en.wikipedia.org/wiki/Contour_integration"
        EXAMPLE = -> { new(sym("x"), sym("y"), sym("z")) }
        # --- end catalog documentation ---

        FUNCTION = {
          name: "contour integral",
          first_value: "subscript",
          second_value: "supscript",
        }.freeze

        node_fields :parameter_one, :parameter_two, :parameter_three,
                    scalars: { hide_function_name: :boolean }, hashes: %i[options]

        def initialize(parameter_one = nil,
                       parameter_two = nil,
                       parameter_three = nil,
                       options = {})
          super(parameter_one, parameter_two, parameter_three)
          @options = options unless options && options.empty?
        end

        def ==(object)
          super && object.options == options
        end

        def to_asciimath(options:)
          if parameter_one
            first_value = "_#{wrapped(parameter_one,
                                      options: options)}"
          end
          if parameter_two
            second_value = "^#{wrapped(parameter_two,
                                       options: options)}"
          end
          "oint#{first_value}#{second_value} #{parameter_three&.to_asciimath(options: options)}".strip
        end

        def to_latex(options:)
          if parameter_one
            first_value = "_#{latex_wrapped(parameter_one,
                                            options: options)}"
          end
          if parameter_two
            second_value = "^#{latex_wrapped(parameter_two,
                                             options: options)}"
          end
          "\\#{class_name}#{first_value}#{second_value} #{parameter_three&.to_latex(options: options)}".strip
        end

        def to_mathml_without_math_tag(intent, options:)
          mo_tag = xml_element("mo")
          mo_tag << invert_unicode_symbols.to_s unless hide_function_name
          return mo_tag unless any_value_exist?

          tag_name = if parameter_one && parameter_two
                       "subsup"
                     else
                       parameter_one ? "sub" : "sup"
                     end
          oint_tag = xml_element("m#{tag_name}")
          XmlHelper.update_nodes(
            oint_tag,
            [
              mo_tag,
              parameter_one&.to_mathml_without_math_tag(intent,
                                                        options: options),
              parameter_two&.to_mathml_without_math_tag(intent,
                                                        options: options),
            ],
          )
          return ternary_intentify(oint_tag, intent) unless parameter_three

          ternary_intentify(
            XmlHelper.update_nodes(
              xml_element("mrow"),
              [
                oint_tag,
                wrap_mrow(
                  parameter_three&.to_mathml_without_math_tag(intent,
                                                              options: options), intent
                ),
              ],
            ),
            intent,
          )
        end

        def to_omml_without_math_tag(display_style, options:)
          if any_value_exist?
            nary = XmlHelper.xml_element("nary", namespace: "m")
            XmlHelper.update_nodes(
              nary,
              [
                narypr((hide_function_name ? "" : "∮"),
                       function_type: "subSup"),
                omml_parameter(parameter_one, display_style, tag_name: "sub",
                                                             options: options),
                omml_parameter(parameter_two, display_style, tag_name: "sup",
                                                             options: options),
                omml_parameter(parameter_three, display_style, tag_name: "e",
                                                               options: options),
              ],
            )
            [nary]
          else
            r_tag = XmlHelper.xml_element("r", namespace: "m")
            t_tag = XmlHelper.xml_element("t", namespace: "m")
            r_tag << (t_tag << "&#x222e;")
            [r_tag]
          end
        end

        def to_unicodemath(options:)
          if parameter_one
            first_value = "_#{unicodemath_parens(parameter_one,
                                                 options: options)}"
          end
          if parameter_two
            second_value = "^#{unicodemath_parens(parameter_two,
                                                  options: options)}"
          end
          mask = self.options&.dig(:mask) if self.options&.key?(:mask)
          "∮#{mask}#{first_value}#{second_value}#{naryand_value(
            parameter_three, options: options
          )}"
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          if obj.value_exist?
            oint = self.class.new(Utility.filter_values(obj.value),
                                  parameter_two, parameter_three)
            oint.hide_function_name = true
            obj.update(oint)
            self.parameter_two = nil
            self.parameter_three = nil
            return
          end

          parameter_three&.line_breaking(obj)
          if obj.value_exist?
            obj.update(Utility.filter_values(obj.value))
          end
        end

        def is_nary_function?
          true
        end

        def intent_names
          { name: ":contour integral" }
        end

        private

        def ternary_intentify(tag, intent)
          intentify(
            tag,
            intent,
            func_name: :naryand,
            intent_name: intent_names[:name],
          )
        end
      end
    end
  end
end
