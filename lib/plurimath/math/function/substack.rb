# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Substack < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "Stacks multiple lines within a subscript or superscript, as under a summation."
        REFERENCE = "https://en.wikibooks.org/wiki/LaTeX/Advanced_Mathematics"
        EXAMPLE = -> { new([Tr.new([Td.new([sym("x")])])]) }
        # --- end catalog documentation ---

        FUNCTION = {
          name: "substack",
          first_value: "above",
          second_value: "below",
        }.freeze

        def to_asciimath(options:)
          "{:#{parameter_one&.compact&.map do |param|
            param.to_asciimath(options: options)
          end&.join(',')}:}"
        end

        def to_latex(options:)
          "\\#{class_name}{#{parameter_one&.compact&.map do |param|
            param.to_latex(options: options)
          end&.join(' \\\\ ')}}"
        end

        def to_mathml_without_math_tag(intent, options:)
          XmlHelper.update_nodes(
            xml_element("mtable"),
            mathml_value(intent, options: options),
          )
        end

        def to_omml_without_math_tag(display_style, options:)
          Table.new(parameter_one).to_omml_without_math_tag(display_style,
                                                            options: options)
        end

        def to_unicodemath(options:)
          "■(#{parameter_one&.compact&.map do |param|
            param.to_unicodemath(options: options)
          end&.join('@')})"
        end
      end
    end
  end
end
