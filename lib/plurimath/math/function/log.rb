# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Log < BinaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "The logarithm operator, carrying a subscript and superscript."
        REFERENCE = "https://en.wikipedia.org/wiki/Logarithm"
        EXAMPLE = -> { new(sym("x"), sym("y")) }
        # --- end catalog documentation ---

        FUNCTION = {
          name: "function apply",
          first_value: "subscript",
          second_value: "supscript",
        }.freeze

        # `log` carries its base/exponent but not its argument; the parser
        # binds the following fenced group via #evaluate_with_argument, so a
        # bare `log` is unsupported.
        def evaluate(evaluator)
          evaluator.unsupported(self)
        end

        def evaluate_with_argument(evaluator, argument)
          base = parameter_one ? evaluator.evaluate_node(parameter_one) : 10
          unless base.positive? && base != 1
            raise Errors::Evaluation::MathDomainError,
                  "log base must be a positive number other than 1"
          end

          argument_value = evaluator.evaluate_node(argument)
          result = evaluator.limited_operation(
            "log_base", [argument_value, base]
          ) { ::Math.log(argument_value, base) }
          result = evaluator.power(result, evaluator.evaluate_node(parameter_two)) if parameter_two
          result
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
          "log#{first_value}#{second_value}"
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
          "\\log#{first_value}#{second_value}"
        end

        def to_html(options:)
          first_value = "<sub>#{parameter_one.to_html(options: options)}</sub>" if parameter_one
          second_value = "<sup>#{parameter_two.to_html(options: options)}</sup>" if parameter_two
          "<i>log</i>#{first_value}#{second_value}"
        end

        def to_omml_without_math_tag(display_style, options:)
          return r_element("log", rpr_tag: false) unless any_value_exist?

          ssubsup   = XmlHelper.xml_element("sSubSup", namespace: "m")
          ssubsuppr = XmlHelper.xml_element("sSubSupPr", namespace: "m")
          ssubsuppr << XmlHelper.pr_element("ctrl", true, namespace: "m")
          XmlHelper.update_nodes(
            ssubsup,
            [
              ssubsuppr,
              e_parameter,
              omml_parameter(parameter_one, display_style, tag_name: "sub",
                                                           options: options),
              omml_parameter(parameter_two, display_style, tag_name: "sup",
                                                           options: options),
            ],
          )
          [ssubsup]
        end

        def to_mathml_without_math_tag(intent, options:)
          first_value = xml_element("mi")
          first_value << "log" unless hide_function_name
          return first_value unless parameter_one || parameter_two

          tag_name = if parameter_two && parameter_one
                       "subsup"
                     else
                       parameter_one ? "sub" : "sup"
                     end
          new_arr = [
            first_value,
            validate_mathml_fields(parameter_one, intent, options: options),
            validate_mathml_fields(parameter_two, intent, options: options),
          ]
          XmlHelper.update_nodes(xml_element("m#{tag_name}"), new_arr)
        end

        def to_unicodemath(options:)
          first_value = sub_value(options: options) if parameter_one
          second_value = sup_value(options: options) if parameter_two
          "log#{first_value}#{second_value}"
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          if obj.value_exist?
            log = self.class.new(Utility.filter_values(obj.value),
                                 parameter_two)
            self.parameter_two = nil
            log.hide_function_name = true
            obj.update(log)
          end
        end

        protected

        def e_parameter
          e_tag = XmlHelper.xml_element("e", namespace: "m")
          return e_tag if hide_function_name

          e_tag << rpr_tag
        end

        def rpr_tag
          rpr_tag = (XmlHelper.xml_element("rPr",
                                        namespace: "m") << msty_tag_with_attrs)
          r_tag = XmlHelper.xml_element("r", namespace: "m")
          t_tag = (XmlHelper.xml_element("t", namespace: "m") << "log")
          XmlHelper.update_nodes(r_tag, [rpr_tag, t_tag])
        end

        def sup_value(options:)
          if parameter_two&.mini_sized? || prime_unicode?(parameter_two)
            parameter_two.to_unicodemath(options: options)
          elsif parameter_two.is_a?(Math::Function::Power)
            "^#{parameter_two.to_unicodemath(options: options)}"
          else
            "^#{unicodemath_parens(parameter_two, options: options)}"
          end
        end

        def sub_value(options:)
          if parameter_one&.mini_sized?
            parameter_one.to_unicodemath(options: options)
          elsif parameter_one.is_a?(Math::Function::Base)
            "_#{parameter_one.to_unicodemath(options: options)}"
          else
            "_#{unicodemath_parens(parameter_one, options: options)}"
          end
        end
      end
    end
  end
end
