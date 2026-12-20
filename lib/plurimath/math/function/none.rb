# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class None < UnaryFunction
        def to_asciimath(**); end

        def to_latex(**); end

        def to_mathml_without_math_tag(_, **)
          XmlHelper.xml_element("none")
        end

        def to_omml_without_math_tag(_, **)
          empty_tag
        end

        def to_unicodemath(**); end
      end
    end
  end
end
