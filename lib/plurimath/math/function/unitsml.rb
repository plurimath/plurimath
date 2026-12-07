# frozen_string_literal: true

Plurimath.load_mml
require "unitsml"

module Plurimath
  module Math
    module Function
      class Unitsml < Core
        autoload :DisplayTreeMethods, "plurimath/math/function/unitsml/display_tree_methods"

        # The parsed form is derived from the text, so only the text and the
        # input string are mapped.
        node_fields scalars: { text: :string, input_string: :string }

        class << self
          # The unitsml gem's Formula for a unit expression. An expression
          # the gem cannot read raises UnitsmlParseError, which names it:
          # left to Math.parse, it would be reported as a formula that
          # failed to parse.
          def parse(text)
            ::Unitsml.parse(text)
          rescue *unreadable_errors => e
            raise Math::UnitsmlParseError.new(text, e.message), cause: nil
          end

          # What the unitsml gem raises for text it cannot read:
          # Parslet::ParseFailed before 0.6.10, Parsanol::ParseFailed in
          # 0.6.10 and 0.6.11, and its own Errors::ParseError after that.
          def unreadable_errors
            @unreadable_errors ||=
              [(::Parslet::ParseFailed if defined?(::Parslet::ParseFailed)),
               (::Parsanol::ParseFailed if defined?(::Parsanol::ParseFailed)),
               (::Unitsml::Errors::ParseError if defined?(::Unitsml::Errors::ParseError))]
                .compact
          end
        end

        def initialize(text = nil)
          @text = text
          @unitsml = self.class.parse(text) if text
        end

        def cloned_objects
          self.class.new(text)
        end

        def ==(other)
          other.is_a?(Unitsml) &&
            other.text == @text
        end

        def to_asciimath(options:)
          formula(options).to_asciimath(options: options)
        end

        def to_latex(options:)
          formula(options).to_latex(options: options)
        end

        # The unicodemath_unit option makes a multi-letter unit symbol read
        # back as one upright run (see FontStyle::Normal#to_unicodemath).
        def to_unicodemath(options:)
          formula(options).to_unicodemath(
            options: options.merge(unicodemath_unit: true),
          )
        end

        def to_html(options:)
          formula(options).to_html(options: options)
        end

        def to_mathml_without_math_tag(intent, options:)
          mathml = formula(options).to_mathml_without_math_tag(intent,
                                                               options: options)
          mathml["unitsml"] = true
          if options&.dig(:unitsml,
                          :xml)
            wrapped_unitsml_xml(mathml, unitsml,
                                options)
          else
            mathml
          end
        end

        def to_omml_without_math_tag(display_style, options:)
          formula(options).to_omml_without_math_tag(display_style,
                                                    options: options)
        end

        def to_asciimath_math_zone(spacing = "", last = false, indent = true,
options:)
          Unitsml.include(DisplayTreeMethods) unless Unitsml < DisplayTreeMethods
          super
        end

        def to_latex_math_zone(spacing = "", last = false, indent = true,
options:)
          Unitsml.include(DisplayTreeMethods) unless Unitsml < DisplayTreeMethods
          super
        end

        def to_mathml_math_zone(spacing = "", last = false, indent = true,
options:)
          Unitsml.include(DisplayTreeMethods) unless Unitsml < DisplayTreeMethods
          super
        end

        def to_omml_math_zone(spacing = "", last = false, indent = true,
options:)
          Unitsml.include(DisplayTreeMethods) unless Unitsml < DisplayTreeMethods
          super
        end

        def to_unicodemath_math_zone(spacing = "", last = false, indent = true,
options:)
          Unitsml.include(DisplayTreeMethods) unless Unitsml < DisplayTreeMethods
          super
        end

        private

        def formula(options)
          unitsml.to_plurimath(options.fetch(:unitsml, {}))
        end

        # A node built by from_hash has only its text, so parse it on first use.
        def unitsml
          @unitsml ||= self.class.parse(text)
        end

        def wrapped_unitsml_xml(mathml, unitsml, options)
          xml = Plurimath.xml_engine.load("<mrow>#{unitsml.to_xml(options.fetch(
                                                                    :unitsml, {}
                                                                  ))}</mrow>")
          xref = xml.nodes.find { |node| node.respond_to?(:[]) }&.[](:id)
          mathml[:xref] = xref if xref
          XmlHelper.update_nodes(mathml, xml.nodes)
        end
      end
    end
  end
end
