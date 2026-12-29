# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Scarries < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "Marks carries or borrows over a row in elementary arithmetic layout."
        REFERENCE = "https://www.w3.org/TR/mathml4/#presm_mscarries"
        EXAMPLE = -> { new(sym("x")) }
        CATALOG_FORMAT_LIMITATIONS = {
          asciimath: {
            status: :limited,
            notes: ["Carry positioning is omitted; only the carried expression is emitted."],
          },
          latexmath: {
            status: :limited,
            notes: ["Carry positioning is omitted; only the carried expression is emitted."],
          },
          omml: {
            status: :limited,
            notes: ["Carry positioning is omitted; only the carried expression is emitted."],
          },
        }.freeze
        # --- end catalog documentation ---

        node_fields :parameter_one, scalars: { hide_function_name: :boolean },
                                    hashes: %i[options]

        def initialize(parameter_one = nil, options = {})
          super(parameter_one)
          @options = options unless options.empty?
        end

        def ==(object)
          super && object&.options == options
        end

        def to_asciimath(options:)
          asciimath_value(options: options)
        end

        def to_latex(options:)
          latex_value(options: options)
        end

        def to_mathml_without_math_tag(intent, options:)
          XmlHelper.update_nodes(
            xml_element("mscarries", attributes: self.options),
            mathml_value(intent, options: options),
          )
        end

        def to_omml_without_math_tag(display_style, options:)
          omml_value(display_style, options: options)
        end
      end
    end
  end
end
