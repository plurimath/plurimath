module Plurimath
  module Math
    module Symbols
      class UpcaseUpsilon < Symbol
        INPUT = {
          unicodemath: [["Upsilon", "&#x3d2;"],
                        parsing_wrapper(["upUpsilon"], lang: :unicode)],
          asciimath: [["Upsilon", "&#x3d2;"],
                      parsing_wrapper(["upUpsilon"], lang: :asciimath)],
          mathml: ["&#x3d2;"],
          latex: [["upUpsilon", "Upsilon", "&#x3d2;"]],
          omml: ["&#x3d2;"],
          html: ["&#x3d2;"],
        }.freeze

        # output methods
        def to_latex(**)
          "\\Upsilon"
        end

        def to_asciimath(**)
          "Upsilon"
        end

        def to_unicodemath(**)
          Utility.html_entity_to_unicode("&#x3d2;")
        end

        def to_mathml_without_math_tag(_, **)
          xml_element("mi") << "&#x3d2;"
        end

        def to_omml_without_math_tag(_, **)
          "&#x3d2;"
        end

        def to_html(**)
          "&#x3d2;"
        end
      end
    end
  end
end
