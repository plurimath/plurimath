# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # Iterative tree metrics of a parsed Plurimath model: node count and
    # depth. The walk reads only the node-holder fields declared through
    # Core.node_fields, via the LutaML model's public +variables+ / +get+
    # accessors, so cached non-tree attributes are never counted. The root
    # formula is at depth 0; each child node adds one level.
    module ModelStats
      CHILD_FIELDS = %i[
        @parameter_one @parameter_two @parameter_three @parameter_four
        @value @open_paren @close_paren @magnitude @coverage_factor
        @coverage_probability @lower @upper @unit @content
      ].freeze

      module_function

      # Returns {"nodes" => Integer, "depth" => Integer} for +root+.
      def measure(root)
        nodes = 0
        max_depth = 0
        stack = [[root, 0]]
        until stack.empty?
          value, depth = stack.pop
          case value
          when Math::Core
            nodes += 1
            max_depth = depth if depth > max_depth
            push_children(stack, value, depth + 1)
          when Array
            value.each { |child| push(stack, child, depth) }
          when Hash
            value.each_value { |child| push(stack, child, depth) }
          end
        end
        { "nodes" => nodes, "depth" => max_depth }
      end

      def push_children(stack, node, depth)
        node.variables.each do |variable|
          next unless CHILD_FIELDS.include?(variable)

          push(stack, node.get(variable), depth)
        end
      end

      def push(stack, value, depth)
        return unless value.is_a?(Math::Core) || value.is_a?(Array) ||
          value.is_a?(Hash)

        stack << [value, depth]
      end

      # True when any node of +root+ is an instance of +klass+.
      def contains?(root, klass)
        stack = [root]
        until stack.empty?
          value = stack.pop
          case value
          when klass then return true
          when Math::Core then push_children(stack, value, 0)
          when Array then stack.concat(value)
          when Hash then stack.concat(value.values)
          end
        end
        false
      end
    end
  end
end
