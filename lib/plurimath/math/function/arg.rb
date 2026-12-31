# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Arg < BinaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "An expression given an `arg` name for reference from an ancestor MathML `intent` annotation."
        REFERENCE = "https://www.w3.org/TR/mathml4/#mixing_intent"
        EXAMPLE = -> { new(sym("x"), sym("x")) }
        CATALOG_FORMAT_LIMITATIONS = {
          asciimath: {
            status: :limited,
            notes: ["The argument name is omitted; only the expression is emitted."],
          },
          latexmath: {
            status: :limited,
            notes: ["The argument name is omitted; only the expression is emitted."],
          },
          omml: {
            status: :limited,
            notes: ["The argument name is omitted; only the expression is emitted."],
          },
        }.freeze
        # --- end catalog documentation ---

        def to_mathml_without_math_tag(intent, options:)
          first_value = parameter_one&.to_mathml_without_math_tag(intent,
                                                                  options: options)
          annotate_mathml(
            first_value,
            :arg,
            Utility.html_entity_to_unicode(parameter_two.value.to_s),
            wrap_existing: parameter_one.is_a?(self.class),
          )
        end

        # The argument name is an annotation, not content: it is written to
        # MathML as `arg` and to UnicodeMath as `ⓐ`, and omitted where the
        # format has no slot for it without printing it as visible text.
        def to_asciimath(options:)
          parameter_one ? parameter_one.to_asciimath(options: options) : ""
        end

        def to_latex(options:)
          parameter_one ? parameter_one.to_latex(options: options) : ""
        end

        def to_html(options:)
          parameter_one ? parameter_one.to_html(options: options) : ""
        end

        def to_omml_without_math_tag(display_style, options:)
          return [] unless parameter_one

          parameter_one.insert_t_tag(display_style, options: options)
        end

        def to_unicodemath(options:)
          first_value = "(#{parameter_two&.to_unicodemath(options: options)} #{parameter_one&.to_unicodemath(options: options)})" if parameter_one || parameter_two
          "ⓐ#{first_value}"
        end
      end
    end
  end
end
