# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Prod < TernaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "The product of a sequence of terms over an index range."
        REFERENCE = "https://en.wikipedia.org/wiki/Product_(mathematics)"
        EXAMPLE = -> { new(sym("x"), sym("y"), sym("z")) }
        # --- end catalog documentation ---

        FUNCTION = {
          name: "prod",
          first_value: "subscript",
          second_value: "supscript",
        }.freeze

        node_fields :parameter_one, :parameter_two, :parameter_three,
                    scalars: { hide_function_name: :boolean }, hashes: %i[options]

        def evaluate(evaluator)
          if parameter_one.nil? || parameter_two.nil? || parameter_three.nil?
            evaluator.unsupported(self)
          end

          Evaluation::Iteration
            .new(evaluator, parameter_one, parameter_two, parameter_three)
            .accumulate(1, :*)
        end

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
          "prod#{first_value}#{second_value} #{parameter_three&.to_asciimath(options: options)}".strip
        end

        def to_latex(options:)
          first_value = "_{#{parameter_one.to_latex(options: options)}}" if parameter_one
          second_value = "^{#{parameter_two.to_latex(options: options)}}" if parameter_two
          "\\prod#{first_value}#{second_value} #{parameter_three&.to_latex(options: options)}".strip
        end

        def to_mathml_without_math_tag(intent, options:)
          first_value = xml_element("mo")
          first_value << invert_unicode_symbols.to_s unless hide_function_name
          return first_value unless any_value_exist?

          munderover_tag = XmlHelper.update_nodes(
            prod_tag_name,
            [
              first_value,
              parameter_one&.to_mathml_without_math_tag(intent,
                                                        options: options),
              parameter_two&.to_mathml_without_math_tag(intent,
                                                        options: options),
            ],
          )
          if parameter_three.nil?
            return ternary_intentify(munderover_tag,
                                     intent)
          end

          mrow = xml_element("mrow")
          XmlHelper.update_nodes(
            mrow,
            [
              munderover_tag,
              wrap_mrow(
                parameter_three&.to_mathml_without_math_tag(intent,
                                                            options: options), intent
              ),
            ].flatten.compact,
          )
          ternary_intentify(mrow, intent)
        end

        def to_html(options:)
          first_value = "<sub>#{parameter_one.to_html(options: options)}</sub>" if parameter_one
          second_value = "<sup>#{parameter_two.to_html(options: options)}</sup>" if parameter_two
          "<i>&prod;</i>#{first_value}#{second_value}"
        end

        def to_omml_without_math_tag(display_style, options:)
          return r_element("&#x220f;", rpr_tag: false) unless any_value_exist?

          nary = XmlHelper.xml_element("nary", namespace: "m")
          XmlHelper.update_nodes(nary,
                               nary_values(display_style, options: options))
          [nary]
        end

        def to_unicodemath(options:)
          first_value = sub_value(options: options) if parameter_one
          second_value = sup_value(options: options) if parameter_two
          mask = options&.dig(:mask) if options&.key?(:mask)
          "#{nary_attr_value}#{mask}#{first_value}#{second_value}#{naryand_value(
            parameter_three, options: options
          )}"
        end

        def nary_values(display_style, options:)
          [
            narypr(hide_function_name ? "" : nary_attr_value),
            omml_parameter(parameter_one, display_style, tag_name: "sub",
                                                         options: options),
            omml_parameter(parameter_two, display_style, tag_name: "sup",
                                                         options: options),
            omml_parameter(parameter_three, display_style, tag_name: "e",
                                                           options: options),
          ]
        end

        def nary_attr_value(**)
          "∏"
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          if obj.value_exist?
            prod = self.class.new(Utility.filter_values(obj.value),
                                  parameter_two, parameter_three)
            prod.hide_function_name = true
            obj.update(prod)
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
          { name: ":product" }
        end

        private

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

        def prod_tag_name
          tag_name = if parameter_two && parameter_one
                       "underover"
                     else
                       parameter_one ? "under" : "over"
                     end
          xml_element("m#{tag_name}")
        end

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
