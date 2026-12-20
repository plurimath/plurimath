# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Table
        class Bmatrix < Table
          # --- Catalog documentation (see Plurimath::Documentation) ---
          DESCRIPTION = "A matrix enclosed in square brackets (curly braces in its capitalized Bmatrix form)."
          REFERENCE = "https://en.wikipedia.org/wiki/Matrix_(mathematics)"
          EXAMPLE = -> { new([Tr.new([Td.new([sym("x")])])]) }
          # --- end catalog documentation ---

          def initialize(value = nil,
                         open_paren = "[",
                         close_paren = "]",
                         options = {})
            super
          end

          def to_latex(options:)
            "\\begin#{opening}#{latex_content(options: options)}\\end#{matrix_class}"
          end

          def to_mathml_without_math_tag(intent, options:)
            table_tag = xml_element("mtable", attributes: table_attribute)
            if intent
              table_tag["intent"] =
                ":matrix(#{value.length},#{td_count})"
            end
            XmlHelper.update_nodes(
              table_tag,
              value&.map do |object|
                object&.to_mathml_without_math_tag(intent, options: options)
              end,
            )
            XmlHelper.update_nodes(
              xml_element("mrow", attributes: intent_attr(intent)),
              [
                mo_element(mathml_parenthesis(open_paren, intent,
                                              options: options)),
                table_tag,
                mo_element(mathml_parenthesis(close_paren, intent,
                                              options: options)),
              ],
            )
          end

          def to_unicodemath(options:)
            unicode_value = value.map do |val|
              val.to_unicodemath(options: options)
            end.join("@")
            "#{matrix_symbol}(#{unicode_value})"
          end

          private

          def matrix_symbol
            capital_bmatrix? ? "Ⓢ" : "ⓢ"
          end

          def capital_bmatrix?
            open_paren.is_a?(Math::Symbols::Paren::Lcurly)
          end

          def intent_attr(intent)
            return {} unless intent

            {
              intent: intent_names[capital_bmatrix? ? :curly_braced_matrix : :bracketed_matrix],
            }
          end
        end
      end
    end
  end
end
