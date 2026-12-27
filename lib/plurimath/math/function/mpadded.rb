# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Mpadded < UnaryFunction
        node_fields :parameter_one, scalars: { hide_function_name: :boolean },
                                    hashes: %i[options]

        ZERO_TAGS = {
          height: "zeroAsc",
          depth: "zeroDesc",
          width: "zeroWid",
        }.freeze

        def initialize(parameter_one = nil, options = {})
          super(parameter_one)
          @options = options unless options.empty?
        end

        def ==(object)
          super &&
            object&.options == options
        end

        def to_asciimath(options:)
          asciimath_value(options: options)
        end

        def to_latex(options:)
          latex_value(options: options)
        end

        def to_mathml_without_math_tag(intent, options:)
          XmlHelper.update_nodes(
            xml_element(class_name, attributes: self.options),
            Array(mathml_value(intent, options: options)),
          )
        end

        def to_omml_without_math_tag(display_style, options:)
          phant   = xml_element("phant", namespace: "m")
          phantpr = xml_element("phantPr", namespace: "m")
          XmlHelper.update_nodes(phantpr, phant_pr)
          phant << phantpr unless phantpr.nodes.empty?

          phant << omml_parameter(parameter_one, display_style, tag_name: "e",
                                                                options: options)
        end

        def to_unicodemath(options:)
          if self.options&.dig(:mpadded)
            "#{mpadded_unicode}#{unicodemath_parens(parameter_one,
                                                    options: options)}"
          elsif self.options&.key?(:mask)
            "⟡(#{self.options[:mask]}&#{parameter_one&.to_unicodemath(options: options)})"
          else
            first_value = "(#{parameter_one.to_unicodemath(options: options)})" if parameter_one
            "⟡#{first_value}"
          end
        end

        def voffset; end

        def voffset=(value); end

        def height=(value)
          set_option(:height, value)
        end

        def depth=(value)
          set_option(:depth, value)
        end

        def width=(value)
          set_option(:width, value)
        end

        protected

        def set_option(option, value)
          return if value.nil?

          @options ||= {}
          @options[option] = value
        end

        def phant_pr
          attributes = { "m:val": "on" }
          options&.filter_map do |atr, value|
            next unless ZERO_TAGS.key?(atr)
            next unless attr_value_zero?(value)

            xml_element(ZERO_TAGS[atr],
                       attributes: attributes)
          end
        end

        def attr_value_zero?(atr)
          !atr.match?(/[1-9]/) && atr.match?(/\d/)
        end

        def mpadded_symbol
          UnicodeMath::Constants::PHANTOM_SYMBOLS.key(options)
        end

        def mpadded_unicode
          UnicodeMath::Constants::UNARY_SYMBOLS[mpadded_symbol]
        end
      end
    end
  end
end
