# frozen_string_literal: true

module Plurimath
  class PresentationProfile
    # Changes exact output tokens once, after layout and identifier semantics.
    class Tokens
      THIN_SPACE_ENTITY = "&#x2009;"
      THIN_SPACE_TEXT = "\u2009" # U+2009 THIN SPACE
      # Function symbols whose upright name is written as a word token.
      # The last two (`sup`, `inf`) and `lim` also cover word-like operator
      # tokens emitted by their dedicated classes.
      FUNCTION_TOKENS = %w[
        abs arccos arcsin arctan arg cos cosh cot coth csc csch deg det dim
        exp gcd glb hom inf ker lcm lg lim liminf limsup ln log lub max min
        mod sec sech sin sinh sup tan tanh
      ].freeze
      CLOSING_OPERAND = [")", "]", "}", "|", "‖", "⟩", "⌋", "⌉"].freeze
      OPENING_OPERAND = ["(", "[", "{", "⟨", "⌊", "⌈", "‖", "|"].freeze
      UNARY_SIGNS = ["+", "-", "−", "±", "∓"].freeze
      private_constant :THIN_SPACE_ENTITY, :THIN_SPACE_TEXT, :FUNCTION_TOKENS,
                       :CLOSING_OPERAND, :OPENING_OPERAND, :UNARY_SIGNS

      def initialize(symbols, spacing, function_spacing: nil, binary_spacing: {})
        @symbols = normalize_symbols(symbols)
        @spacing = normalize_spacing(spacing, "operator_spacing")
        @binary_spacing = normalize_spacing(binary_spacing,
                                            "binary_operator_spacing")
        @function_spacing = normalize_function_spacing(function_spacing)
        freeze
      end

      def apply(node, format, spacing: true)
        return node if @symbols.empty? && @spacing.empty? &&
                       @binary_spacing.empty? && !@function_spacing
        return node unless node.respond_to?(:nodes)

        apply_token(node, format)
        allow_spacing = spacing && !explicit_font?(node, format)
        node.nodes.each do |child|
          apply(child, format, spacing: allow_spacing) unless child.is_a?(String)
        end
        apply_function_spacing(node, format) if @function_spacing && allow_spacing
        if format == :mathml && !@binary_spacing.empty? && allow_spacing
          apply_binary_spacing(node)
        end
        node
      end

      private

      def explicit_font?(node, format)
        format == :mathml && node.respond_to?(:[]) && !node["mathvariant"].nil?
      end

      def apply_token(node, format)
        token = format == :mathml ? %w[mi mo].include?(node.name) : node.name == "m:t"
        if token && node.nodes.all? { |child| child.is_a?(String) }
          name = Utility.html_entity_to_unicode(node.nodes.join)
          Plurimath.xml_engine.replace_nodes(node, @symbols[name]) if @symbols.key?(name)
          if format == :mathml && node.name == "mo"
            @spacing.fetch(name, {}).each do |attribute, width|
              node[attribute] = width unless node[attribute]
            end
          end
        elsif format == :omml && node.name == "m:chr"
          name = Utility.html_entity_to_unicode(node["m:val"] || node["val"])
          if @symbols.key?(name)
            node.remove_attr("m:val")
            node.remove_attr("val")
            node.set_attr("m:val" => @symbols[name])
          end
        end
      end

      def apply_function_spacing(node, format)
        return unless node.respond_to?(:nodes)

        if format == :mathml
          insertions = []
          children = node.nodes
          children.each_with_index do |child, index|
            next unless function_name_token?(child)
            next unless argument_follows?(children[index + 1])

            insertions << index + 1
          end
          insertions.reverse_each do |index|
            node.insert_in_nodes(index, mathml_thin_space)
          end
        elsif format == :omml
          node.nodes.each do |child|
            next unless node_name(child) == "m:func"

            add_omml_function_space(child)
          end
        end
      end

      def add_omml_function_space(func)
        children = func.nodes
        name = children.find { |child| node_name(child) == "m:fName" }
        argument = children.find { |child| node_name(child) == "m:e" }
        return unless name && argument
        return unless FUNCTION_TOKENS.include?(text_content(name).strip)
        return if thin_space_omml?(argument.nodes.first)

        argument.insert_in_nodes(0, omml_thin_space)
      end

      def apply_binary_spacing(node)
        children = node.nodes
        children.each_with_index do |child, index|
          next unless node_name(child) == "mo"

          token = token_text(child)
          widths = @binary_spacing[token]
          next unless widths
          next unless binary_position?(children, index)

          widths.each do |attribute, width|
            child[attribute] = width unless child[attribute]
          end
        end
      end

      def binary_position?(children, index)
        return false if index.zero?
        return false unless operand?(children[index - 1])

        right_operand?(children, index)
      end

      def right_operand?(children, index)
        following = children[index + 1]
        return false if following.nil?

        if node_name(following) == "mo" && UNARY_SIGNS.include?(token_text(following))
          return operand?(children[index + 2])
        end

        operand?(following)
      end

      def operand?(node)
        return false if node.nil? || node.is_a?(String)

        name = node_name(node)
        return true if name.nil? || name == "mspace"
        return true unless name == "mo"

        text = token_text(node)
        CLOSING_OPERAND.include?(text)
      end

      def function_name_token?(node)
        name = node_name(node)
        return false unless %w[mi mo].include?(name)
        return false unless node.nodes.all? { |child| child.is_a?(String) }

        FUNCTION_TOKENS.include?(token_text(node))
      end

      def argument_follows?(node)
        return false if node.nil? || node.is_a?(String)
        return false if thin_space_node?(node)

        name = node_name(node)
        return true unless name == "mo"

        text = token_text(node)
        return true if OPENING_OPERAND.include?(text)
        return true if text == "\u2061" # U+2061 function application

        false
      end

      def thin_space_node?(node)
        node_name(node) == "mo" && token_text(node) == THIN_SPACE_TEXT
      end

      def thin_space_omml?(node)
        return false unless node_name(node) == "m:r"

        normalized_text(node) == THIN_SPACE_TEXT
      end

      def mathml_thin_space
        XmlHelper.ox_element(
          "mo", attributes: { lspace: "0", rspace: "0" }
        ) << THIN_SPACE_ENTITY
      end

      def omml_thin_space
        run = XmlHelper.ox_element("r", namespace: "m")
        run << (XmlHelper.ox_element("t", namespace: "m") << THIN_SPACE_ENTITY)
        run
      end

      def node_name(node)
        node.respond_to?(:name) ? node.name : nil
      end

      def token_text(node)
        return "" unless node.respond_to?(:nodes)
        return "" unless node.nodes.all? { |child| child.is_a?(String) }

        Utility.html_entity_to_unicode(node.nodes.join)
      end

      def normalized_text(node)
        Utility.html_entity_to_unicode(text_content(node))
      end

      def text_content(node)
        return node if node.is_a?(String)
        return "" unless node.respond_to?(:nodes)

        node.nodes.map { |child| text_content(child) }.join
      end

      def normalize_symbols(symbols)
        raise ArgumentError, "symbols must be a Hash" unless symbols.is_a?(Hash)

        symbols.each_with_object({}) do |(name, replacement), result|
          unless replacement.is_a?(String) && !replacement.empty? &&
              !replacement.match?(/[&\x00-\x1f\x7f]/)
            raise ArgumentError, "symbols requires nonempty token text without ampersands or control characters"
          end
          result[name.to_s.dup.freeze] = replacement.dup.freeze
        end.freeze
      end

      def normalize_spacing(spacing, option)
        raise ArgumentError, "#{option} must be a Hash" unless spacing.is_a?(Hash)

        spacing.each_with_object({}) do |(name, widths), result|
          unless widths.is_a?(Hash) && (widths.keys - %i[lspace rspace]).empty? &&
              widths.values.all? { |width| width.is_a?(String) && width.match?(/\A(?:\d+(?:\.\d+)?|\.\d+)em\z/) }
            raise ArgumentError, "#{option} requires lspace/rspace lengths in em"
          end
          result[name.to_s.dup.freeze] = widths.transform_values { |width| width.dup.freeze }.freeze
        end.freeze
      end

      def normalize_function_spacing(value)
        return if value.nil?
        return :thin if value == :thin

        raise ArgumentError, "Unknown function_spacing: #{value.inspect}"
      end
    end
  end
end
