# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Ceil < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "The ceiling of a value, rounded up to an integer."
        REFERENCE = "https://en.wikipedia.org/wiki/Floor_and_ceiling_functions"
        EXAMPLE = -> { new(sym("x")) }
        # --- end catalog documentation ---

        node_fields :parameter_one, scalars: { hide_function_name: :boolean,
                                               open_paren: :boolean,
                                               close_paren: :boolean }

        def to_latex(options:)
          "{\\lceil #{latex_value(options: options)} \\rceil}"
        end

        def to_mathml_without_math_tag(intent, options:)
          first_value = mathml_value(intent, options: options)
          unless open_paren
            first_value&.insert(0,
                                paren_node("&#x2308;"))
          end
          first_value = first_value << paren_node("&#x2309;") unless close_paren
          XmlHelper.update_nodes(xml_element("mrow"), first_value)
        end

        def to_omml_without_math_tag(display_style, options:)
          lceil = Symbols::Symbol.new("⌈") unless open_paren
          rceil = Symbols::Symbol.new("⌉") unless close_paren
          fenced = Fenced.new(lceil, Array(parameter_one), rceil)
          Array(fenced.to_omml_without_math_tag(display_style,
                                                options: options))
        end

        def to_html(options:)
          first_value = "<i>#{parameter_one.to_html(options: options)}</i>" if parameter_one
          "<i>&#x2308;</i>#{first_value}<i>&#x2309;</i>"
        end

        def to_unicodemath(options:)
          first_value = "&#x2308;" unless open_paren
          second_value = "&#x2309;" unless close_paren
          "#{first_value}#{parameter_one&.to_unicodemath(options: options)}#{second_value}"
        end

        def evaluate(evaluator)
          evaluator.evaluate_node(parameter_one).ceil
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

        def paren_node(value)
          xml_element("mo") << value
        end
      end
    end
  end
end
