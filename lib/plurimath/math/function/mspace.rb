# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Mspace < Core
        # The MathML <mspace> token: its width, height and depth as authored
        # (CSS lengths), each nil when absent.
        node_fields values: %i[width height depth]

        def initialize(width = nil, height = nil, depth = nil)
          @width = width
          @height = height
          @depth = depth
        end

        def ==(object)
          object.class == self.class &&
            object.width == width &&
            object.height == height &&
            object.depth == depth
        end

        def to_mathml_without_math_tag(_, **)
          attributes = {}
          attributes[:width] = width if width
          attributes[:height] = height if height
          attributes[:depth] = depth if depth
          XmlHelper.xml_element("mspace", attributes: attributes)
        end

        def to_latex(**)
          width ? "\\hspace{#{width}}" : ""
        end

        def to_asciimath(**)
          ""
        end

        def to_unicodemath(**)
          ""
        end

        def to_html(**)
          ""
        end

        def to_omml_without_math_tag(_, **)
          empty_tag
        end
      end
    end
  end
end
