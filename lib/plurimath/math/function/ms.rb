# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Ms < UnaryFunction
        # MathML's default quotes are the straight quotation mark; the writers
        # have always spelled the typographic ones, and keep doing so when the
        # source authors neither quote.
        DEFAULT_LQUOTE = "“"
        DEFAULT_RQUOTE = "”"

        node_fields :parameter_one, scalars: { hide_function_name: :boolean },
                                    hashes: %i[options]

        def initialize(parameter_one = nil, options = {})
          super(parameter_one)
          @options = options unless options.empty?
        end

        def ==(object)
          super && object&.options == options
        end

        def to_mathml_without_math_tag(_intent, **)
          XmlHelper.xml_element("ms", attributes: options) << parameter_one
        end

        def to_asciimath(**)
          "\"#{lquote}#{parameter_one}#{rquote}\""
        end

        def to_latex(**)
          "\\text{#{lquote}#{parameter_one}#{rquote}}"
        end

        def to_omml_without_math_tag(_display_style, **)
          # ECMA-376 has no bare m:t: the literal is a plain run.
          r_element("#{lquote}#{parameter_one}#{rquote}")
        end

        # A font style builds the run around the literal itself.
        def font_style_t_tag(*)
          [XmlHelper.xml_element("t", namespace: "m") << "#{lquote}#{parameter_one}#{rquote}"]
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

        protected

        def lquote
          quote(:lquote, DEFAULT_LQUOTE)
        end

        def rquote
          quote(:rquote, DEFAULT_RQUOTE)
        end

        def quote(key, default)
          value = options&.[](key)
          value.nil? ? default : value
        end
      end
    end
  end
end
