# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Text < UnaryFunction
        autoload :DisplayTreeMethods, "plurimath/math/function/text/display_tree_methods"

        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "Typesets its argument as literal text."
        REFERENCE = "https://developer.mozilla.org/en-US/docs/Web/MathML/Reference/Element/mtext"
        EXAMPLE = -> { new("x") }
        # --- end catalog documentation ---

        node_fields :parameter_one, scalars: { hide_function_name: :boolean },
                                    symbols: %i[lang]

        PARSER_REGEX = %r{unicode\[:(?<unicode>\w{1,})\]}

        def initialize(parameter_one = "", lang: nil)
          super(parameter_one)
          @lang = lang
        end

        def ==(object)
          object.class == self.class &&
            object.parameter_one == parameter_one
        end

        # A text notation takes the characters: the markup readers keep a
        # token's text as entity references, and those are neither AsciiMath
        # nor LaTeX.
        def to_asciimath(**)
          text = Utility.html_entity_to_unicode(parse_text("asciimath") || parameter_one)
          "\"#{text}\""
        end

        def to_mathml_without_math_tag(_intent, **)
          text = xml_element("mtext")
          return text unless parameter_one

          text << (parse_text("mathml") || parameter_one)
        end

        def to_latex(**)
          text_value = Utility.html_entity_to_unicode(parse_text("latex") || parameter_one)
          "\\text{#{text_value}}"
        end

        def to_html(**)
          parse_text("html") || parameter_one
        end

        # An argument or an oMath holds runs: ECMA-376 has no bare m:t, so a
        # text is a run wherever it is written.
        def to_omml_without_math_tag(display_style, options:)
          insert_t_tag(display_style, options: options)
        end

        # A font style builds the run around the text itself.
        def font_style_t_tag(*)
          [t_tag]
        end

        def to_unicodemath(**)
          return unless value

          value&.start_with?("\\") ? value : "\"#{Utility.html_entity_to_unicode(value)}\""
        end

        def insert_t_tag(_display_style, **)
          r_tag = XmlHelper.xml_element("r", namespace: "m")
          if @lang&.to_s != "omml"
            rpr_tag = XmlHelper.xml_element("rPr", namespace: "m")
            rpr_tag << msty_tag_with_attrs
            r_tag << rpr_tag
          end
          r_tag << t_tag
          [r_tag]
        end

        def t_tag
          text = XmlHelper.xml_element("t", namespace: "m")
          text << (parse_text("omml") || parameter_one)
          text
        end

        def validate_function_formula
          false
        end

        # OMML emits variable text runs as Text nodes. Only a plain, non-blank
        # string names a variable; rich content (arrays/formulas) or a missing
        # value does not.
        def variable_name
          return unless parameter_one.is_a?(String)

          stripped = parameter_one.strip
          stripped unless stripped.empty?
        end

        def evaluate(evaluator)
          name = variable_name
          evaluator.unsupported(self) unless name

          evaluator.value_for(name)
        end

        def to_asciimath_math_zone(spacing, _, _, options:)
          Text.include(DisplayTreeMethods) unless Text < DisplayTreeMethods
          super
        end

        def to_latex_math_zone(spacing, _, _, options:)
          Text.include(DisplayTreeMethods) unless Text < DisplayTreeMethods
          super
        end

        def to_mathml_math_zone(spacing, _, _, options:)
          Text.include(DisplayTreeMethods) unless Text < DisplayTreeMethods
          super
        end

        def to_omml_math_zone(spacing, _, _, display_style:, options:)
          Text.include(DisplayTreeMethods) unless Text < DisplayTreeMethods
          super
        end

        def to_unicodemath_math_zone(spacing, _, _, options:)
          Text.include(DisplayTreeMethods) unless Text < DisplayTreeMethods
          super
        end

        def value
          parameter_one
        end

        def element_order=(*); end

        def value=(text)
          text = text.join if text.is_a?(Array)
          entities = HTMLEntities.new
          symbols  = Mathml::Constants::UNICODE_SYMBOLS.transform_keys(&:to_s)
          text     = entities.encode(entities.decode(text), :hexadecimal)
          symbols.each do |code, string|
            text = text.gsub(code.downcase, "unicode[:#{string}]")
          end
          self.parameter_one = text
        end

        protected

        def symbol_value(unicode)
          Mathml::Constants::UNICODE_SYMBOLS.invert[unicode] ||
            Mathml::Constants::SYMBOLS.invert[unicode]
        end

        def parse_text(lang)
          html_value = first_value(lang).dup
          html_value&.gsub(PARSER_REGEX) do |_text|
            last_match = Regexp.last_match
            case lang
            when "mathml", "html", "omml"
              symbol_value(last_match[:unicode])
            else
              last_match[:unicode]
            end
          end
        end

        def first_value(lang)
          if lang == "omml"
            entities = HTMLEntities.new
            entities.encode(
              entities.decode(parameter_one&.gsub(/ /, "&#xa0;")),
              :hexadecimal,
            )
          else
            parameter_one
          end
        end
      end
    end
  end
end
