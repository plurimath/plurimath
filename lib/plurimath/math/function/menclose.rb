# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Menclose < BinaryFunction
        # --- Catalog documentation (see Plurimath::Documentation) ---
        # Menclose wraps a single visible expression, so the catalog lists it as
        # unary (overriding BinaryFunction's :binary) to match the site.
        CATALOG_TYPE = :unary
        DESCRIPTION = "An expression wrapped in an enclosing notation, such as a box, circle, or strike."
        REFERENCE = "https://developer.mozilla.org/en-US/docs/Web/MathML/Reference/Element/menclose"
        EXAMPLE = -> { new("box", sym("x")) }
        CATALOG_FORMAT_LIMITATIONS = {
          asciimath: {
            status: :unavailable,
            notes: ["Enclosure notations without a supported AsciiMath representation are explicitly refused."],
          },
          latexmath: {
            status: :limited,
            notes: ["Box is emitted as \\boxed; other enclosure notations are explicitly refused."],
          },
        }.freeze
        # --- end catalog documentation ---

        FUNCTION = {
          name: "enclosure",
          first_value: "enclosure type",
          second_value: "expression",
        }.freeze
        FOUR_SIDED_NOTATIONS = {
          top: "hideTop",
          bottom: "hideBot",
          left: "hideLeft",
          right: "hideRight",
        }.freeze
        STRIKES_NOTATIONS = {
          horizontalstrike: "strikeH",
          verticalstrike: "strikeV",
          updiagonalstrike: "strikeBLTR",
          downdiagonalstrike: "strikeTLBR",
        }.freeze

        def to_asciimath(options:)
          raise Plurimath::Errors::UnsupportedSerialization, "Unsupported AsciiMath enclosure: #{parameter_one.inspect}"
        end

        def to_mathml_without_math_tag(intent, options:)
          attributes = { notation: parameter_one }
          menclose = xml_element("menclose", attributes: attributes)
          if parameter_two
            menclose << parameter_two.to_mathml_without_math_tag(intent,
                                                                 options: options)
          end
          menclose
        end

        def to_latex(options:)
          unless parameter_one == "box"
            raise Plurimath::Errors::UnsupportedSerialization, "Unsupported LaTeX enclosure: #{parameter_one.inspect}"
          end

          "\\boxed{#{parameter_two&.to_latex(options: options)}}"
        end

        def to_html(options:)
          second_value = parameter_two&.to_html(options: options)
          "<menclose notation=\"#{parameter_one}\">#{second_value}</menclose>"
        end

        def to_omml_without_math_tag(display_style, options:)
          borderbox = xml_element("borderBox", namespace: "m")
          XmlHelper.update_nodes(
            borderbox,
            [
              borderboxpr,
              omml_parameter(parameter_two, display_style, tag_name: "e",
                                                           options: options),
            ],
          )
          [borderbox]
        end

        def to_unicodemath(options:)
          if unicode_symbol?
            "#{unicode_symbol}#{unicodemath_parens(parameter_two,
                                                   options: options)}"
          elsif masked_class?
            first_value = ModelHelper.notations_to_mask(parameter_one) if parameter_one
            second_value = parameter_two&.to_unicodemath(options: options) if parameter_two
            "▭(#{first_value}&#{second_value})"
          end
        end

        protected

        def borderboxpr
          return if %w[box circle roundedbox].include?(parameter_one)

          borderpr = xml_element("borderBoxPr", namespace: "m")
          four_sided_notations(borderpr)
          strikes_notations(borderpr)
          borderpr
        end

        def four_sided_notations(borderpr)
          return if %w[box circle roundedbox].any? do |value|
            parameter_one.include?(value)
          end

          FOUR_SIDED_NOTATIONS.each do |side, rep|
            border_xml_element(rep, !parameter_one.include?(side.to_s), borderpr)
          end
        end

        def strikes_notations(borderpr)
          STRIKES_NOTATIONS.each do |strike, rep|
            border_xml_element(rep, parameter_one.include?(strike.to_s),
                              borderpr)
          end
        end

        def border_xml_element(tag_name, condition, borderpr)
          return unless condition

          borderpr << xml_element(
            tag_name,
            namespace: "m",
            attributes: { "m:val": "on" },
          )
        end

        def masked_class?
          Utility::MASK_CLASSES.values.any? { |mask| parameter_one.include?(mask) }
        end

        def unicode_symbol
          class_name = Utility::UNICODEMATH_MENCLOSE_FUNCTIONS.key(parameter_one)
          UnicodeMath::Constants::UNARY_ARG_FUNCTIONS[class_name] ||
            UnicodeMath::Constants::UNARY_SYMBOLS[class_name]
        end

        def unicode_symbol?
          Utility::UNICODEMATH_MENCLOSE_FUNCTIONS.value?(parameter_one)
        end
      end
    end
  end
end
