# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Frac < BinaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "A fraction with a numerator over a denominator."
        REFERENCE = "https://en.wikipedia.org/wiki/Fraction"
        EXAMPLE = -> { new(sym("x"), sym("y")) }
        # --- end catalog documentation ---

        node_fields :parameter_one, :parameter_two,
                    scalars: { hide_function_name: :boolean }, hashes: %i[options]

        FUNCTION = {
          name: "fraction",
          first_value: "numerator",
          second_value: "denominator",
        }.freeze

        def initialize(parameter_one = nil,
                       parameter_two = nil,
                       options = {})
          super(parameter_one, parameter_two)
          @options = options if options && !options&.empty?
        end

        def ==(object)
          super &&
            object.options == options
        end

        def to_asciimath(options:)
          first_value = "(#{parameter_one&.to_asciimath(options: options)})" if parameter_one
          second_value = "(#{parameter_two&.to_asciimath(options: options)})" if parameter_two
          "frac#{first_value}#{second_value}"
        end

        def to_mathml_without_math_tag(intent, options:)
          tag_name = hide_function_name ? "mrow" : "mfrac"
          mathml_value = [
            parameter_one&.to_mathml_without_math_tag(intent, options: options),
            parameter_two&.to_mathml_without_math_tag(intent, options: options),
          ]
          frac_tag = xml_element(tag_name)
          if tag_name == "mfrac" && self.options
            frac_tag.set_attr(self.options.reject do |opt|
              opt == :choose
            end)
          end
          XmlHelper.update_nodes(frac_tag, mathml_value)
          if intent
            update_derivative(frac_tag, mathml_value[0],
                              mathml_value[1])
          end
          frac_tag = options[:presentation_profile]&.layout&.mathml_fraction(frac_tag, self) || frac_tag
          intentify(frac_tag, intent, func_name: :frac, options: intent_names)
        end

        def to_latex(options:)
          first_value = parameter_one&.to_latex(options: options)
          two_value = parameter_two&.to_latex(options: options)
          "\\frac{#{first_value}}{#{two_value}}"
        end

        def to_omml_without_math_tag(display_style, options:)
          f_element = XmlHelper.xml_element("f", namespace: "m")
          XmlHelper.update_nodes(
            f_element,
            [
              options[:presentation_profile]&.layout&.omml_fraction(fpr_element, self) || fpr_element,
              omml_parameter(parameter_one, display_style, tag_name: "num",
                                                           options: options),
              omml_parameter(parameter_two, display_style, tag_name: "den",
                                                           options: options),
            ],
          )
        end

        def to_unicodemath(options:)
          return unicodemath_fraction if self.options&.dig(:unicodemath_fraction)
          # Render each part once: the ⊘ form does not use the parenthesized
          # parts, and computing them first doubled the work at every
          # nesting level.
          return unicodemath_displaystyle(options) if unicodemath_displaystyle?

          if parameter_one
            first_value = unicodemath_parens(parameter_one,
                                             options: options)
          end
          if parameter_two
            second_value = unicodemath_parens(parameter_two,
                                              options: options)
          end
          return "#{first_value}/#{second_value}" unless self.options

          return "#{first_value}¦#{second_value}" if self.options&.key?(:linethickness)

          "#{first_value}∕#{second_value}" if self.options&.key?(:ldiv)
        end

        def evaluate(evaluator)
          evaluator.divide(
            evaluator.evaluate_node(parameter_one),
            evaluator.evaluate_node(parameter_two),
          )
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          if obj.value_exist?
            frac = self.class.new(Utility.filter_values(obj.value),
                                  parameter_two)
            frac.hide_function_name = true
            obj.update(frac)
            self.parameter_two = nil
            return
          end

          parameter_two&.line_breaking(obj)
          if obj.value_exist?
            frac = self.class.new(nil, Utility.filter_values(obj.value))
            frac.hide_function_name = true
            obj.update(frac)
          end
        end

        def choose_frac(options:)
          if parameter_one
            first_value = unicodemath_parens(parameter_one,
                                             options: options)
          end
          if parameter_two
            second_value = unicodemath_parens(parameter_two,
                                              options: options)
          end
          "#{first_value}⒞#{second_value}"
        end

        def intent_names
          {
            derivative: ":derivative",
            partial_derivative: ":partial-derivative",
          }
        end

        protected

        def unicodemath_displaystyle?
          return false unless options
          return false if options.key?(:linethickness)

          options.key?(:displaystyle)
        end

        def unicodemath_displaystyle(options)
          "#{parameter_one.to_unicodemath(options: options)}⊘#{parameter_two.to_unicodemath(options: options)}"
        end

        def fpr_element
          fpr_element = XmlHelper.xml_element("fPr", namespace: "m")
          if options
            attributes = { "m:val": attr_value }
            fpr_element << XmlHelper.xml_element("type", namespace: "m",
                                                         attributes: attributes)
          end
          fpr_element << XmlHelper.pr_element("ctrl", true, namespace: "m")
        end

        def attr_value
          if options[:linethickness] == "0"
            "noBar"
          else
            options[:bevelled] == "true" ? "skw" : "bar"
          end
        end

        def unicodemath_fraction
          frac_array = [parameter_one.value.to_i, parameter_two.value.to_i]
          UnicodeMath::Constants::UNICODE_FRACTIONS.key(frac_array)
        end

        def update_derivative(_tag, num, den)
          return if %w[mi mo mn].include?(num&.name)

          intent = num.is_a?(::Array) ? num.first["intent"] : num&.nodes&.first&.[]("intent")
          return unless intent
          return unless intent.start_with?(":derivative") && intent.end_with?(",)")

          num.nodes.first["intent"] =
            num.nodes.first["intent"].gsub(/,\)$/,
                                           ",#{validate_derivative(den.nodes)})")
        end

        def validate_derivative(den_nodes)
          str = ""
          if den_nodes.first.name == "mi"
            node = den_nodes[1]
            if %w[msub msup].include?(node.name)
              case node.nodes.first.name
              when "mi"
                str += Utility.html_entity_to_unicode(node.nodes.first.nodes.first)
              when "mrow"
                node.nodes.first.nodes.each do |element|
                  break unless element.name == "mi"

                  str += Utility.html_entity_to_unicode(element.nodes.first)
                end
              end
            end
          end
          str
        end
      end
    end
  end
end
