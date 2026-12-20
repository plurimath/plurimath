# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Underset < BinaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        DESCRIPTION = "An expression set as an underscript below a base."
        REFERENCE = "https://developer.mozilla.org/en-US/docs/Web/MathML/Reference/Element/munder"
        EXAMPLE = -> { new(sym("x"), sym("y")) }
        # --- end catalog documentation ---

        node_fields :parameter_one, :parameter_two,
                    scalars: { hide_function_name: :boolean }, hashes: %i[options]

        FUNCTION = {
          name: "underscript",
          first_value: "underscript value",
          second_value: "base expression",
        }.freeze

        def initialize(
          parameter_one = nil,
          parameter_two = nil,
          options = {}
        )
          super(parameter_one, parameter_two)
          @options = options unless options.nil?
        end

        def to_mathml_without_math_tag(intent, options:)
          value_array = [
            validate_mathml_fields(parameter_two, intent, options: options),
            validate_mathml_fields(parameter_one, intent, options: options),
          ]
          XmlHelper.update_nodes(xml_element("munder", attributes: self.options),
                               value_array)
        end

        def to_omml_without_math_tag(display_style, options:)
          if !display_style
            base = Base.new(parameter_two, parameter_one)
            return base.to_omml_without_math_tag(display_style,
                                                 options: options)
          end

          if @options[:accentunder]
            return group_chr(display_style, options: options)
          end

          limlow   = XmlHelper.xml_element("limLow", namespace: "m")
          limlowpr = XmlHelper.xml_element("limLowPr", namespace: "m")
          limlowpr << XmlHelper.pr_element("ctrl", true, namespace: "m")
          XmlHelper.update_nodes(
            limlow,
            [
              limlowpr,
              omml_parameter(parameter_two, display_style, tag_name: "e",
                                                           options: options),
              omml_parameter(parameter_one, display_style, tag_name: "lim",
                                                           options: options),
            ],
          )
          [limlow]
        end

        def group_chr(display_style, options:)
          groupchr = XmlHelper.xml_element("groupChr", namespace: "m")
          groupchrpr = XmlHelper.xml_element("groupChrPr", namespace: "m")
          chr = XmlHelper.xml_element("chr", namespace: "m",
                                             attributes: { "m:val" => "_" })
          pos = XmlHelper.xml_element("pos", namespace: "m",
                                             attributes: { "m:val" => "bot" })
          groupchrpr << chr
          groupchrpr << pos
          XmlHelper.update_nodes(
            groupchr,
            [
              groupchrpr,
              omml_parameter(parameter_two, display_style, tag_name: "e",
                                                           options: options),
            ],
          )
          [groupchr]
        end

        def to_unicodemath(options:)
          if horizontal_brackets?
            return "#{parameter_one.to_unicodemath(options: options)}#{unicodemath_parens(
              parameter_two, options: options
            )}"
          end
          if unicode_classes_accent?(parameter_two)
            return "#{parameter_two.to_unicodemath(options: options)}_#{unicodemath_parens(
              parameter_one, options: options
            )}"
          end
          if unicode_accent?(parameter_one)
            return "#{unicodemath_parens(parameter_two,
                                         options: options)}#{unicodemath_field_value(parameter_one)}"
          end

          "#{unicodemath_parens(parameter_two,
                                options: options)}┬#{parameter_one.to_unicodemath(options: options)}"
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          if obj.value_exist?
            obj.update(self.class.new(Utility.filter_values(obj.value),
                                      parameter_two))
            self.parameter_two = nil
            return
          end

          parameter_two&.line_breaking(obj)
          if obj.value_exist?
            obj.update(self.class.new(nil, Utility.filter_values(obj.value)))
          end
        end

        def new_nary_function(fourth_value)
          Nary.new(parameter_two, parameter_one, nil, fourth_value,
                   { type: "undOvr" })
        end

        def is_nary_function?
          parameter_two.is_nary_function? || parameter_two.is_nary_symbol?
        end

        protected

        def unicode_accent?(field)
          return false unless field.is_a?(Math::Symbols::Symbol)

          match_unicode?(unicodemath_field_value(field))
        end

        def horizontal_brackets?
          return false unless parameter_one.is_a?(Math::Symbols::Symbol)

          UnicodeMath::Constants::HORIZONTAL_BRACKETS.value?(unicodemath_field_value(parameter_one))
        end

        def unicode_classes_accent?(field)
          field.is_a?(Math::Function::Obrace) || field.is_a?(Math::Function::Ubrace)
        end

        def match_unicode?(unicode)
          UnicodeMath::Constants::DIACRITIC_BELOWS.include?(unicode) ||
            UnicodeMath::Constants::ACCENT_SYMBOLS.has_value?(unicode)
        end
      end
    end
  end
end
