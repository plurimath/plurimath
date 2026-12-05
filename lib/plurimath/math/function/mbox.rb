# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Mbox < UnaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "Typesets its argument in a single-line text box."
        REFERENCE = "https://latexref.xyz/_005cmbox-_0026-_005cmakebox.html"
        EXAMPLE = -> { new("x") }
        # --- end catalog documentation ---

        def to_asciimath(options:)
          Text.new(parameter_one).to_asciimath(options: options)
        end

        def to_mathml_without_math_tag(intent, options:)
          Text.new(parameter_one).to_mathml_without_math_tag(intent,
                                                             options: options)
        end

        def to_latex(**)
          "\\mbox{#{parameter_one}}"
        end

        def to_html(**)
          parameter_one
        end

        def to_omml_without_math_tag(display_style, options:)
          Text.new(parameter_one).to_omml_without_math_tag(display_style,
                                                           options: options)
        end

        # A font style builds the run around the text itself.
        def font_style_t_tag(*)
          Text.new(parameter_one).font_style_t_tag
        end

        def to_unicodemath(options:)
          Text.new(parameter_one).to_unicodemath(options: options)
        end
      end
    end
  end
end
