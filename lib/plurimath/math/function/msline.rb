# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Msline < UnaryFunction
        node_fields :parameter_one, scalars: { hide_function_name: :boolean },
                                    hashes: %i[options]

        def initialize(parameter_one = nil, options = {})
          super(parameter_one)
          @options = options unless options.empty?
        end

        def ==(object)
          super && object&.options == options
        end

        def to_asciimath(**); end

        def to_latex(**); end

        def to_mathml_without_math_tag(_intent, **)
          xml_element("msline", attributes: options)
        end

        def to_omml_without_math_tag(display_style, **); end

        def to_unicodemath(**); end
      end
    end
  end
end
