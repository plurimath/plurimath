# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Norm < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "The norm of its argument, written between double bars."
        REFERENCE = "https://en.wikipedia.org/wiki/Norm_(mathematics)"
        EXAMPLE = -> { new(sym("x")) }
        # --- end catalog documentation ---

        node_fields :parameter_one, scalars: { hide_function_name: :boolean,
                                               open_paren: :boolean,
                                               close_paren: :boolean }

        def to_asciimath(options:)
          parameter_one.is_a?(Table) ? "norm#{parameter_one.to_asciimath(options: options)}" : super
        end

        def to_latex(options:)
          "{\\lVert #{parameter_one&.to_latex(options: options)} \\rVert}"
        end

        def to_mathml_without_math_tag(intent, options:)
          first_value = Array(parameter_one&.to_mathml_without_math_tag(intent,
                                                                        options: options))
          first_value.insert(0, xml_element("mo") << "&#x2225;") unless open_paren
          first_value = first_value << (xml_element("mo") << "&#x2225;") unless close_paren
          XmlHelper.update_nodes(xml_element("mrow"), first_value)
        end

        def to_unicodemath(options:)
          first_value = "&#x2016;" unless open_paren
          second_value = "&#x2016;" unless close_paren
          "#{first_value}#{parameter_one&.to_unicodemath(options: options)}#{second_value}"
        end

        def to_omml_without_math_tag(display_style, options:)
          array = []
          array << r_element("∥") unless open_paren
          array += Array(omml_value(display_style, options: options))
          array << r_element("∥") unless close_paren
          array
        end

        def line_breaking(obj)
          parameter_one.line_breaking(obj)
          if obj.value_exist?
            norm_object = self.class.new(Utility.filter_values(obj.value))
            norm_object.open_paren = true
            norm_object.close_paren = false
            obj.update(norm_object)
            self.close_paren = true
            self.open_paren = false unless open_paren
          end
        end
      end
    end
  end
end
