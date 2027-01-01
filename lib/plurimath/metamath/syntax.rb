# frozen_string_literal: true

module Plurimath
  class Metamath
    # Parses Metamath token expressions into Formula nodes using the syntax
    # patterns ($a statements of non-assertion typecodes) that the database
    # declares, plus a small built-in grammar for bare expressions. Literal
    # tokens map to the shared symbol classes; variables map to their Greek
    # classes for the set.mm wff names.
    class Syntax
      DEFAULT_FLOAT_TYPES = Plurimath.shareable({
        "ph" => "wff", "ps" => "wff", "ch" => "wff", "th" => "wff",
        "ta" => "wff", "et" => "wff", "ze" => "wff", "si" => "wff",
        "rh" => "wff", "mu" => "wff", "la" => "wff", "ka" => "wff",
        "x" => "setvar", "y" => "setvar", "z" => "setvar", "w" => "setvar",
        "v" => "setvar", "u" => "setvar", "t" => "setvar",
        "A" => "class", "B" => "class", "C" => "class", "D" => "class",
        "F" => "class", "G" => "class", "R" => "class", "S" => "class",
        "V" => "class", "X" => "class", "Y" => "class"
      }.freeze)

      GREEK = Plurimath.shareable({
        "ph" => "Phi", "ps" => "Psi", "ch" => "Chi", "th" => "Theta",
        "ta" => "Tau", "et" => "Eta", "ze" => "Zeta", "si" => "Sigma",
        "rh" => "Rho", "mu" => "Mu", "la" => "Lambda", "ka" => "Kappa"
      }.freeze)

      DEFAULT_PATTERNS = Plurimath.shareable({
        "wff" => [
          ["(", [:var, "wff"], "->", [:var, "wff"], ")"],
          ["(", [:var, "wff"], "<->", [:var, "wff"], ")"],
          ["(", [:var, "wff"], "/\\", [:var, "wff"], ")"],
          ["(", [:var, "wff"], "\\/", [:var, "wff"], ")"],
          ["-.", [:var, "wff"]],
          ["(", [:var, "wff"], ")"],
          ["A.", [:var, "setvar"], [:var, "wff"]],
          ["E.", [:var, "setvar"], [:var, "wff"]],
          [[:var, "class"], "=", [:var, "class"]],
          [[:var, "class"], "e.", [:var, "class"]],
          [[:var, "class"], "C_", [:var, "class"]],
          [[:var, "setvar"], "e.", [:var, "setvar"]],
          [[:var, "setvar"], "e.", [:var, "class"]],
          [[:var, "setvar"], "=", [:var, "setvar"]],
        ],
        "class" => [
          ["{", [:var, "setvar"], "|", [:var, "wff"], "}"],
          ["(", [:var, "class"], "+", [:var, "class"], ")"],
          ["(", [:var, "class"], "-", [:var, "class"], ")"],
          ["(", [:var, "class"], "x.", [:var, "class"], ")"],
          ["-u", [:var, "class"]],
        ],
      }.freeze)

      DELIMITERS = Plurimath.shareable({
        %w[( )] => %i[Lround Rround],
        %w[{ }] => %i[Lcurly Rcurly],
        ["[", "]"] => %i[Lsquare Rsquare],
        ["<.", ">."] => %i[Langle Rangle],
      }.freeze)
      MAX_DEPTH = 64

      def initialize
        @patterns = Hash.new { |hash, key| hash[key] = [] }
        @float_types = DEFAULT_FLOAT_TYPES.dup
        DEFAULT_PATTERNS.each do |typecode, patterns|
          patterns.each { |parts| @patterns[typecode] << parts }
        end
      end

      def register_variable(name, typecode)
        @float_types[name] = typecode
      end

      def typecodes
        @patterns.keys
      end

      def snapshot_state
        [@patterns.transform_values(&:dup), @float_types.dup]
      end

      def restore_state(state)
        patterns, float_types = state
        @patterns = Hash.new { |hash, key| hash[key] = [] }
        patterns.each { |typecode, entries| @patterns[typecode] = entries.dup }
        @float_types = float_types.dup
      end

      def define(typecode, tokens)
        parts = tokens.map do |token|
          variable_type = @float_types[token]
          variable_type ? [:var, variable_type] : token
        end
        @patterns[typecode].unshift(parts)
      end

      def parse_statement(typecode, tokens)
        target = assertion_typecode?(typecode) ? "wff" : typecode
        target = "wff" if @patterns[target].empty?
        result = parse(target, tokens, 0, 0)
        unless result && result[1] == tokens.size
          raise ParseError.new(
            tokens.join(" "),
            "cannot parse #{typecode} expression #{tokens.join(' ').inspect}",
          )
        end

        formula = result[0]
        formula.is_a?(Math::Formula) ? formula : Math::Formula.new([formula])
      end

      private

      def assertion_typecode?(typecode)
        typecode == "|-"
      end

      def parse(typecode, tokens, index, depth)
        return nil if depth > MAX_DEPTH

        @patterns[typecode].each do |parts|
          matched = try_pattern(parts, tokens, index, depth)
          return matched if matched
        end
        variable_match(typecode, tokens, index)
      end

      def try_pattern(parts, tokens, index, depth)
        children = []
        position = index
        parts.each do |part|
          if part.is_a?(Array)
            matched = parse(part[1], tokens, position, depth + 1)
            return nil unless matched

            child, position = matched
            children << child
          else
            return nil unless tokens[position] == part

            children << token_node(part)
            position += 1
          end
        end
        [assemble(parts, children), position]
      end

      def assemble(parts, children)
        quantifier = quantifier_node(parts, children)
        return quantifier if quantifier

        delimiter = DELIMITERS[[parts.first, parts.last]]
        return Math::Formula.new(children) unless delimiter

        open_class, close_class = delimiter
        Math::Function::Fenced.new(
          Math::Symbols::Paren.const_get(open_class).new,
          children[1...-1],
          Math::Symbols::Paren.const_get(close_class).new,
        )
      end

      # A. x ph and E. x ph become the shared Quantifier node.
      def quantifier_node(parts, children)
        return nil unless parts.size == 3 && parts[1] == [:var, "setvar"] &&
          parts[2] == [:var, "wff"]

        kind = case parts.first
               when "A." then :forall
               when "E." then :exists
               end
        return nil unless kind

        variable = children[1]
        name = variable.respond_to?(:value) ? variable.value.to_s : nil
        body = children[2]
        return nil unless name && body

        body = Math::Formula.new([body]) unless body.is_a?(Math::Formula)
        Plurimath::Lean::Quantifier.new(
          kind,
          [Plurimath::Lean::Binder.new(:bare, [name], nil)],
          body,
        )
      end

      def variable_match(typecode, tokens, index)
        token = tokens[index]
        return nil unless token && @float_types[token] == typecode

        [variable_node(token), index + 1]
      end

      def variable_node(name)
        class_name = GREEK[name]
        return Math::Symbols::Symbol.new(name) unless class_name

        Math::Symbols.const_get(class_name).new
      end

      def token_node(token)
        case token
        when "->" then Math::Symbols::Rightarrow.new
        when "<->" then Math::Symbols::Leftrightarrow.new
        when "-." then Math::Symbols::Lnot.new
        when "/\\" then Math::Symbols::Land.new
        when "\\/" then Math::Symbols::Lor.new
        when "A." then Math::Symbols::Aa.new
        when "E." then Math::Symbols::Exi.new
        when "e." then Math::Symbols::In.new
        when "=" then Math::Symbols::Equal.new
        when "=/=" then Math::Symbols::Ne.new
        when "+" then Math::Symbols::Plus.new
        when "-", "-u" then Math::Symbols::Minus.new
        when "x." then Math::Symbols::Times.new
        when "(/)" then Math::Symbols::Emptyset.new
        when "C_" then Math::Symbols::Symbol.new("&#x2286;")
        when "C." then Math::Symbols::Symbol.new("&#x2282;")
        when "u." then Math::Symbols::Symbol.new("&#x222a;")
        when "i^i" then Math::Symbols::Symbol.new("&#x2229;")
        when "U." then Math::Symbols::Symbol.new("&#x22c3;")
        when "|^|" then Math::Symbols::Symbol.new("&#x22c2;")
        else Math::Symbols::Symbol.new(token)
        end
      end
    end
  end
end
