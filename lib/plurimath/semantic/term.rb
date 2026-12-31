# frozen_string_literal: true

module Plurimath
  module Semantic
    # An immutable node of the canonical term tree.
    #
    # Two terms are equal when their kind, name and arguments are equal.
    # +roles+ only labels argument positions for diagnostics and never
    # affects equality. +canonical+ is the deterministic textual form the
    # public `canonical_form` API returns.
    class Term
      IDENTIFIER = /\A[\p{L}_][\p{L}\p{N}_']*\z/

      KINDS = %i[symbol number text unit bound absent call sequence].freeze

      attr_reader :kind, :name, :args, :roles

      def initialize(kind:, name:, args: [], roles: nil)
        raise ArgumentError, "unknown term kind #{kind.inspect}" unless KINDS.include?(kind)
        if roles && roles.length != args.length
          raise ArgumentError, "roles length must match args length"
        end

        @kind = kind
        @name = name.to_s.dup.freeze
        @args = args.map { |arg| arg.nil? ? ABSENT : arg }.freeze
        @roles = roles&.map(&:to_sym)&.freeze
        freeze
      end

      class << self
        def symbol(name)
          new(kind: :symbol, name: name)
        end

        def number(name)
          new(kind: :number, name: name)
        end

        def text(name)
          new(kind: :text, name: name)
        end

        def unit(name)
          new(kind: :unit, name: name)
        end

        def bound(depth)
          new(kind: :bound, name: depth.to_s)
        end

        def absent
          ABSENT
        end

        def call(name, args = [], roles: nil)
          new(kind: :call, name: name, args: args, roles: roles)
        end

        def sequence(args = [], name: "row")
          new(kind: :sequence, name: name, args: args)
        end
      end

      ABSENT = new(kind: :absent, name: "")

      def call?
        kind == :call
      end

      def sequence?
        kind == :sequence
      end

      # A sequence term is the fallback shape for a token list the precedence
      # ladder could not read as one expression.
      def fallback_row?
        kind == :sequence && name == "row"
      end

      # Deterministic canonical text. Parentheses, roles and source spelling
      # are gone; only the canonical term remains.
      def canonical
        case kind
        when :absent then "_"
        when :bound then "$#{name}"
        when :number then name
        when :symbol
          IDENTIFIER.match?(name) ? name : "sym(#{name.inspect})"
        when :text then "text(#{name.inspect})"
        when :unit then "unit(#{name.inspect})"
        when :call, :sequence
          "#{name}(#{args.map(&:canonical).join(', ')})"
        end
      end
      alias to_s canonical

      # Total order key used for associative/commutative operand ordering.
      def sort_key
        canonical
      end

      def ==(other)
        other.is_a?(Term) &&
          kind == other.kind &&
          name == other.name &&
          args == other.args
      end
      alias eql? ==

      def hash
        [kind, name, args].hash
      end
    end
  end
end
