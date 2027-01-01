# frozen_string_literal: true

module Plurimath
  module Math
    module Compile
      # Iterative tree metrics used by the contract's depth and node limits.
      # The walk reads only fields declared as node holders in Core's
      # node_fields, through Core#variables and Core#get, so cached
      # attributes such as a parsed OpenMath snapshot are never counted.
      module TreeLimits
        ROOT_DEPTH = 0
        CHILD_FIELDS = %i[
          @parameter_one @parameter_two @parameter_three @parameter_four
          @value @open_paren @close_paren @magnitude @coverage_factor
          @coverage_probability @lower @upper @unit @content
        ].freeze
        private_constant :CHILD_FIELDS

        module_function

        # Returns [nodes, depth] for +root+. The root formula is at depth 0;
        # each child node adds one. Arrays and hashes holding nodes do not
        # add a level themselves.
        def measure(root)
          nodes = 0
          max_depth = ROOT_DEPTH
          stack = [[root, ROOT_DEPTH]]
          until stack.empty?
            value, depth = stack.pop
            case value
            when Core
              nodes += 1
              max_depth = depth if depth > max_depth
              push_children(stack, value, depth + 1)
            when Array
              value.each { |child| push(stack, child, depth) }
            when Hash
              value.each_value { |child| push(stack, child, depth) }
            end
          end
          [nodes, max_depth]
        end

        def push_children(stack, node, depth)
          node.variables.each do |variable|
            next unless CHILD_FIELDS.include?(variable)

            push(stack, node.get(variable), depth)
          end
        end

        def push(stack, value, depth)
          return unless value.is_a?(Core) || value.is_a?(Array) ||
            value.is_a?(Hash)

          stack << [value, depth]
        end
      end
    end
  end
end
