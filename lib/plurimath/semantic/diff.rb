# frozen_string_literal: true

module Plurimath
  module Semantic
    # One structured difference between two canonical terms.
    class Difference
      MAX_TEXT = 200

      attr_reader :path, :kind, :left, :right, :message

      def initialize(path:, kind:, left:, right:, message:)
        @path = path.map(&:to_s).freeze
        @kind = kind
        @left = left
        @right = right
        @message = message.freeze
        freeze
      end

      # "body.subscript.args[1]" style location; "(root)" for the top term.
      def location
        path.empty? ? "(root)" : path.join(".")
      end

      def to_h
        {
          "path" => path,
          "kind" => kind.to_s,
          "left" => left,
          "right" => right,
          "message" => message,
        }
      end

      def ==(other)
        other.is_a?(Difference) &&
          path == other.path &&
          kind == other.kind &&
          left == other.left &&
          right == other.right &&
          message == other.message
      end
      alias eql? ==

      def hash
        [path, kind, left, right, message].hash
      end
    end

    # The structured result of comparing two canonical terms under a profile.
    #
    # #equivalent? is true when the terms are equal. Otherwise #differences
    # lists, in deterministic traversal order, the first divergent node of
    # each mismatching branch with its path and the two canonical subterms.
    class Diff
      attr_reader :profile, :left, :right, :differences

      def initialize(left:, right:, profile:)
        @profile = profile
        @left = left
        @right = right
        @differences = []
        compare(left, right, [], @differences)
        @differences.freeze
        freeze
      end

      def equivalent?
        differences.empty?
      end

      def to_h
        {
          "profile" => profile.label,
          "equivalent" => equivalent?,
          "left" => left.canonical,
          "right" => right.canonical,
          "differences" => differences.map(&:to_h),
        }
      end

      def to_s
        return "equivalent (profile: #{profile.label})" if equivalent?

        lines = ["not equivalent (profile: #{profile.label})"]
        differences.each_with_index do |difference, index|
          lines << "  #{index + 1}. [#{difference.location}] " \
                   "#{difference.kind}: #{difference.message}"
        end
        lines.join("\n")
      end

      private

      def compare(left, right, path, out)
        return if left == right

        unless left.kind == right.kind
          out << Difference.new(
            path: path, kind: :kind_mismatch,
            left: clip(left), right: clip(right),
            message: "node kind differs: #{left.kind} vs #{right.kind}"
          )
          return
        end

        case left.kind
        when :call, :sequence
          compare_compound(left, right, path, out)
        when :unit
          out << Difference.new(
            path: path, kind: :unit_mismatch,
            left: clip(left), right: clip(right),
            message: "unit differs: #{left.name.inspect} vs " \
                     "#{right.name.inspect}"
          )
        else
          out << Difference.new(
            path: path, kind: :value_mismatch,
            left: clip(left), right: clip(right),
            message: "#{left.kind} differs: #{left.name.inspect} vs " \
                     "#{right.name.inspect}"
          )
        end
      end

      def compare_compound(left, right, path, out)
        if left.name != right.name
          out << Difference.new(
            path: path, kind: :head_mismatch,
            left: clip(left), right: clip(right),
            message: "head differs: #{left.name} vs #{right.name}"
          )
        end
        if left.args.length != right.args.length
          out << Difference.new(
            path: path, kind: :arity_mismatch,
            left: clip(left), right: clip(right),
            message: "arity differs: #{left.args.length} vs " \
                     "#{right.args.length}"
          )
        end
        [left.args.length, right.args.length].min.times do |index|
          compare(left.args[index], right.args[index],
                  path + [segment(left, index)], out)
        end
      end

      def segment(term, index)
        role = term.roles && term.roles[index]
        role ? role.to_s : "args[#{index}]"
      end

      def clip(term)
        text = term.canonical
        return text if text.length <= Difference::MAX_TEXT

        "#{text[0, Difference::MAX_TEXT]}..."
      end
    end
  end
end
