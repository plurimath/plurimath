# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Stackrel < BinaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "An expression stacked above another, typically over a relation."
        REFERENCE = "https://developer.mozilla.org/en-US/docs/Web/MathML/Reference/Element/mover"
        EXAMPLE = -> { new(sym("x"), sym("y")) }
        # --- end catalog documentation ---

        FUNCTION = {
          name: "stackrel",
          first_value: "above",
          second_value: "below",
        }.freeze

        node_fields :parameter_one, :parameter_two,
                    scalars: { hide_function_name: :boolean },
                    hashes: %i[options]

        def initialize(parameter_one = nil, parameter_two = nil, options = {})
          super(parameter_one, parameter_two)
          @options = options unless options.empty?
        end

        def ==(object)
          super && object&.options == options
        end

        def to_asciimath(options:)
          first_value  = wrapped(parameter_one, options: options)
          second_value = wrapped(parameter_two, options: options)
          "#{class_name}#{first_value}#{second_value}"
        end

        def to_mathml_without_math_tag(intent, options:)
          XmlHelper.update_nodes(
            xml_element("mover"),
            [
              mathml_values(parameter_two, intent, options: options),
              mathml_values(parameter_one, intent, options: options),
            ],
          )
        end

        def to_html(options:)
          first_value = parameter_one&.to_html(options: options)
          second_value = parameter_two&.to_html(options: options)
          "#{first_value}#{second_value}"
        end

        def to_omml_without_math_tag(display_style, options:)
          limupp   = XmlHelper.xml_element("limUpp", namespace: "m")
          limupppr = XmlHelper.xml_element("limUppPr", namespace: "m")
          limupppr << XmlHelper.pr_element("ctrl", true, namespace: "m")
          XmlHelper.update_nodes(
            limupp,
            [
              limupppr,
              omml_parameter(parameter_two, display_style, tag_name: "e",
                                                           options: options),
              omml_parameter(parameter_one, display_style, tag_name: "lim",
                                                           options: options),
            ],
          )
          [limupp]
        end

        def to_unicodemath(options:)
          first_value = "(#{parameter_one&.to_unicodemath(options: options)})"
          second_value = "(#{parameter_two&.to_unicodemath(options: options)})"
          "#{second_value}┴#{first_value}"
        end

        def line_breaking(obj)
          parameter_one.line_breaking(obj)
          if obj.value_exist?
            obj.update(self.class.new(Utility.filter_values(obj.value),
                                      parameter_two))
            self.parameter_two = nil
          end
        end

        protected

        def wrapped(field, options:)
          string = field&.to_asciimath(options: options) || ""
          string.start_with?("(") ? string : "(#{string})"
        end

        def mathml_values(field, intent, options:)
          xml_element("mrow") << (field&.to_mathml_without_math_tag(intent,
                                                                   options: options) || "")
        end
      end
    end
  end
end
