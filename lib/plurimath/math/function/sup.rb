# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Sup < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "The supremum (least upper bound) of a set."
        REFERENCE = "https://en.wikipedia.org/wiki/Infimum_and_supremum"
        EXAMPLE = -> { new(sym("x")) }
        # --- end catalog documentation ---

        def to_mathml_without_math_tag(intent, options:)
          mo_tag = xml_element("mo") << "sup"
          first_value = mathml_value(intent, options: options)
          unless hide_function_name
            first_value = mathml_value(intent, options: options)&.insert(0,
                                                                         mo_tag)
          end
          XmlHelper.update_nodes(
            xml_element("mrow"),
            first_value,
          )
        end

        def to_omml_without_math_tag(display_style, options:)
          array = []
          array << r_element("sup", rpr_tag: false) unless hide_function_name
          array += Array(omml_value(display_style, options: options))
          array
        end
      end
    end
  end
end
