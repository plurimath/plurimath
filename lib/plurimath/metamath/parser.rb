# frozen_string_literal: true

module Plurimath
  class Metamath
    # Reads a Metamath database's statement structure: $c/$v declarations,
    # $f/$e hypotheses, $d disjoint-variable conditions, $a syntax axioms
    # and assertion axioms, $p theorems with opaque proofs, and ${ $} scopes.
    class Parser
      def initialize(text)
        @text = text.to_s
        @tokens = Tokenizer.new(@text).tokens
        @index = 0
        @constants = []
        @variables = []
        @floating = []
        @essential = []
        @disjoint = []
        @stack = []
        @syntax = Syntax.new
        @theorems = []
      end

      def parse
        parse_database
      end

      private

      def parse_database
        return parse_bare if bare_expression?

        until eof?
          case current
          when "$c" then parse_constants
          when "$v" then parse_variables
          when "$f" then parse_floating
          when "$e" then parse_essential
          when "$d" then parse_disjoint
          when "$a" then parse_axiom
          when "$p" then parse_theorem
          when "${"
            advance
            push_frame
          when "$}"
            advance
            pop_frame
          else
            error("unexpected token #{current.inspect}")
          end
        end
        error("no theorem or axiom found") if @theorems.empty?
        Math::Formula.new(@theorems)
      end

      def bare_expression?
        @tokens.first && !@tokens.first.start_with?("$")
      end

      def parse_bare
        if @tokens.first == "|-"
          body = @syntax.parse_statement("|-", @tokens.drop(1))
          return Math::Formula.new([Math::Symbols::Vdash.new] + body.value)
        end
        @syntax.parse_statement("wff", @tokens)
      end

      def parse_constants
        advance
        @constants.concat(read_until("$."))
      end

      def parse_variables
        advance
        @variables.concat(read_until("$."))
      end

      def parse_floating
        advance
        typecode = expect_value
        variable = expect_value
        expect("$.")
        @floating << { typecode: typecode, variable: variable }
        @syntax.register_variable(variable, typecode)
      end

      def parse_essential
        advance
        typecode = expect_value
        tokens = read_until("$.")
        @essential << { typecode: typecode, tokens: tokens }
      end

      def parse_disjoint
        advance
        variables = read_until("$.")
        @disjoint << variables.join(" ") unless variables.empty?
      end

      def parse_axiom
        advance
        first = expect_value
        label, typecode = axiom_head(first)
        content = read_until("$.")
        if typecode == "|-"
          @theorems << build_theorem(:axiom, label, typecode, content, nil)
        else
          @syntax.define(typecode, content)
        end
      end

      # $a carries an optional label: `$a wff ... $.` is an unlabeled syntax
      # axiom, `$a ax-1 |- ... $.` a labeled assertion. A typecode known from
      # the frame or a previous declaration names itself; otherwise a known
      # second token is the typecode and the first is the label.
      def axiom_head(first)
        known = known_typecodes
        return [nil, first] if known.include?(first)

        if current && known.include?(current)
          typecode = current
          advance
          return [first, typecode]
        end
        [nil, first]
      end

      def known_typecodes
        typecodes = @floating.map { |floating| floating[:typecode] }
        typecodes << "|-"
        typecodes.concat(@syntax.typecodes)
        typecodes.uniq
      end

      def parse_theorem
        advance
        label = expect_value
        typecode = expect_value
        content = read_until("$=")
        proof_tokens = read_until("$.")
        proof = proof_tokens.empty? ? nil : proof_tokens.join(" ")
        @theorems << build_theorem(:theorem, label, typecode, content, proof)
      end

      def build_theorem(kind, label, typecode, content, proof)
        statement = @syntax.parse_statement(typecode, content)
        hypotheses = @floating.map do |floating|
          Hypothesis.new(:floating, typecode: floating[:typecode],
                                    variable: floating[:variable])
        end
        hypotheses.concat(@essential.map do |essential|
          Hypothesis.new(
            :essential, typecode: essential[:typecode],
                        tokens: essential[:tokens],
                        formula: @syntax.parse_statement(essential[:typecode],
                                                         essential[:tokens])
          )
        end)
        Theorem.new(label, kind: kind, typecode: typecode, tokens: content,
                           statement: statement, hypotheses: hypotheses,
                           disjoint: @disjoint.dup, proof: proof)
      end

      def push_frame
        @stack << [@floating.dup, @essential.dup, @disjoint.dup,
                   @syntax.snapshot_state]
      end

      def pop_frame
        error("unmatched $}") if @stack.empty?

        @floating, @essential, @disjoint, state = @stack.pop
        @syntax.restore_state(state)
      end

      def read_until(terminator)
        values = []
        until eof? || current == terminator
          error("unexpected directive #{current.inspect}") if current.start_with?("$")

          values << current
          advance
        end
        error("expected #{terminator.inspect}") unless current == terminator
        advance
        values
      end

      def expect_value
        token = current
        error("expected a token, found #{token.inspect}") if token.nil? ||
          token.start_with?("$")
        advance
        token
      end

      def expect(terminator)
        error("expected #{terminator.inspect}") unless current == terminator
        advance
      end

      def current
        @tokens[@index]
      end

      def eof?
        @index >= @tokens.length
      end

      def advance
        @index += 1
      end

      def error(detail)
        raise ParseError.new(@text, detail)
      end
    end
  end
end
