# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Int < TernaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "An integral of an expression, with optional lower and upper limits."
        REFERENCE = "https://en.wikipedia.org/wiki/Integral"
        EXAMPLE = -> { new(sym("x"), sym("y"), sym("z")) }
        # --- end catalog documentation ---

        FUNCTION = {
          name: "integral",
          first_value: "lower limit",
          second_value: "upper limit",
          third_value: "integrand",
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
          "int#{first_value}#{second_value} #{parameter_three&.to_asciimath(options: options)}".strip
        end

        def to_latex(options:)
          first_value = "_{#{parameter_one.to_latex(options: options)}}" if parameter_one
          second_value = "^{#{parameter_two.to_latex(options: options)}}" if parameter_two
          "\\#{class_name}#{first_value}#{second_value} #{parameter_three&.to_latex(options: options)}".strip
        end

        def to_mathml_without_math_tag(intent, options:)
          base_element = (XmlHelper.xml_element("mo") << invert_unicode_symbols.to_s)
          return base_element unless any_value_exist?

          msubsup_tag = options[:presentation_profile]&.layout&.mathml_limits(self, :integral) ||
            XmlHelper.xml_element("msubsup")
          XmlHelper.update_nodes(
            msubsup_tag,
            [
              base_element,
              (validate_mathml_tag(parameter_one, intent, options: options) unless
                %w[mover msup].include?(msubsup_tag.name)),
              (validate_mathml_tag(parameter_two, intent, options: options) unless
                %w[munder msub].include?(msubsup_tag.name)),
            ],
          )
          msubsup_tag = masked_tag(msubsup_tag) if self.options&.key?(:mask)
          return msubsup_tag if parameter_three.nil?

          mrow = xml_element("mrow")
          XmlHelper.update_nodes(
            mrow,
            [
              msubsup_tag,
              wrap_mrow(
                parameter_three&.to_mathml_without_math_tag(intent,
                                                            options: options), intent
              ),
            ].flatten.compact,
          )
          intentify(mrow, intent, func_name: :naryand,
                                  intent_name: intent_names[:name])
        end

        def to_omml_without_math_tag(display_style, options:)
          if any_value_exist?
            nary = XmlHelper.xml_element("nary", namespace: "m")
            XmlHelper.update_nodes(nary,
                                 nary_array(display_style, options: options))
            [nary]
          else
            r_tag = XmlHelper.xml_element("r", namespace: "m")
            t_tag = XmlHelper.xml_element("t", namespace: "m")
            r_tag << (t_tag << "&#x222b;")
            [r_tag]
          end
        end

        def to_unicodemath(options:)
          first_value = sub_value(options: options) if parameter_one
          second_value = sup_value(options: options) if parameter_two
          mask = self.options&.dig(:mask) if self.options&.key?(:mask)
          "∫#{mask}#{first_value}#{second_value}#{naryand_value(
            parameter_three, options: options
          )}"
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          if obj.value_exist?
            int = Int.new(Utility.filter_values(obj.value), parameter_two,
                          parameter_three)
            int.hide_function_name = true
            obj.update(int)
            self.parameter_two = nil
            self.parameter_three = nil
            return
          end

          parameter_three&.line_breaking(obj)
          if obj.value_exist?
            obj.update(Utility.filter_values(obj.value))
          end
        end

        def nary_array(display_style, options:)
          symbol = hide_function_name ? "" : "∫"
          [
            narypr(symbol, function_type: options[:presentation_profile]&.layout&.limits(self, :integral) || "subSup"),
            omml_parameter(parameter_one, display_style, tag_name: "sub",
                                                         options: options),
            omml_parameter(parameter_two, display_style, tag_name: "sup",
                                                         options: options),
            omml_parameter(parameter_three, display_style, tag_name: "e",
                                                           options: options),
          ]
        end

        def is_nary_function?
          true
        end

        def intent_names
          { name: ":integral" }
        end

        protected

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
