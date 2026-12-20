module Plurimath
  module Math
    module Symbols
      class Rightarrowsupset < Symbol
        INPUT = {
          unicodemath: [["&#x2b44;"],
                        parsing_wrapper(["rightarrowsupset"], lang: :unicode)],
          asciimath: [["&#x2b44;"],
                      parsing_wrapper(["rightarrowsupset"], lang: :asciimath)],
          mathml: ["&#x2b44;"],
          latex: [["rightarrowsupset", "&#x2b44;"]],
          omml: ["&#x2b44;"],
          html: ["&#x2b44;"],
        }.freeze

        # output methods
        def to_latex(**)
          "\\rightarrowsupset"
        end

        def to_asciimath(**)
          parsing_wrapper("rightarrowsupset", lang: :asciimath)
        end

        def to_unicodemath(**)
          Utility.html_entity_to_unicode("&#x2b44;")
        end

        def to_mathml_without_math_tag(_, **)
          xml_element("mi") << "&#x2b44;"
        end

        def to_omml_without_math_tag(_, **)
          "&#x2b44;"
        end

        def to_html(**)
          "&#x2b44;"
        end
      end
    end
  end
end
