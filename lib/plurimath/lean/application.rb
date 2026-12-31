# frozen_string_literal: true

module Plurimath
  class Lean
    # Function application as Lean and OpenMath write it: a head term applied
    # to one or more argument terms. Juxtaposition is multiplication in the
    # flat Formula token stream, so application needs its own node to keep
    # the OpenMath OMA head/argument structure.
    class Application < Math::Core
      node_fields :head, :arguments, collections: %i[arguments]

      def initialize(head = nil, arguments = [])
        super()
        @head = head
        @arguments = Array(arguments)
      end

      def ==(other)
        other.is_a?(self.class) &&
          other.head == head &&
          other.arguments == arguments
      end

      def parts
        [head, *arguments].compact
      end

      def to_mathml_without_math_tag(intent = false, options: {})
        nodes = parts.map do |part|
          part.to_mathml_without_math_tag(intent, options: options)
        end
        XmlHelper.update_nodes(xml_element("mrow"), nodes)
      end

      def to_latex(options: {})
        parts.map { |part| latex_part(part, options: options) }.join(" ")
      end

      def to_asciimath(options: {})
        head.to_asciimath(options: options) +
          arguments.map do |argument|
            " #{asciimath_part(argument, options: options)}"
          end.join
      end

      def to_unicodemath(options: {})
        head_text = head.to_unicodemath(options: options)
        arguments_text = arguments.map do |argument|
          argument.to_unicodemath(options: options)
        end.join(" ")
        "#{head_text}⁡#{arguments_text}"
      end

      def to_html(options: {})
        parts.map { |part| html_part(part, options: options) }.join(" ")
      end

      def to_omml_without_math_tag(display_style = true, options: {})
        parts.flat_map do |part|
          Array(part.insert_t_tag(display_style, options: options))
        end
      end

      private

      def latex_part(node, options:)
        text = node.to_latex(options: options)
        compound?(node) ? "\\left( #{text} \\right)" : text
      end

      def html_part(node, options:)
        text = node.to_html(options: options)
        compound?(node) ? "(#{text})" : text
      end

      def asciimath_part(node, options:)
        text = node.to_asciimath(options: options)
        compound?(node) ? "(#{text})" : text
      end

      def compound?(node)
        node.is_a?(Math::Formula) && node.value.size > 1
      end
    end
  end
end
