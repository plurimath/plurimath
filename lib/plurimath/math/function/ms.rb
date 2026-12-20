# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Ms < UnaryFunction
        def to_mathml_without_math_tag(_intent, **)
          XmlHelper.xml_element("ms") << parameter_one
        end

        def to_asciimath(**)
          "\"“#{parameter_one}”\""
        end

        def to_latex(**)
          "\\text{“#{parameter_one}”}"
        end

        def to_omml_without_math_tag(_display_style, **)
          # ECMA-376 has no bare m:t: the literal is a plain run.
          r_element("“#{parameter_one}”")
        end

        # A font style builds the run around the literal itself.
        def font_style_t_tag(*)
          [XmlHelper.xml_element("t", namespace: "m") << "“#{parameter_one}”"]
        end

        def to_unicodemath(options:)
          Text.new(parameter_one).to_unicodemath(options: options)
        end

        def value
          parameter_one
        end

        def value=(content)
          @parameter_one = content.is_a?(Array) ? content.join(" ") : content
        end
      end
    end
  end
end
