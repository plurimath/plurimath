# frozen_string_literal: true

module Plurimath
  module Math
    module Evaluation
      # Resolves operator precedence over the flat token sequences stored in
      # Formula#value, delegating operands and folds to a backend. The numeric
      # evaluator computes values; the semantic display builds a transient view.
      #
      # Standard recursive-descent precedence ladder — each level parses its
      # operands at the next-tighter level, so the operands of `+`/`-` are
      # whole multiplicative expressions, and so on down to single operands:
      #   parse_relation -> parse_additive -> parse_multiplicative -> parse_unary
      #     -> parse_power -> parse_operand
      class ExpressionParser
        def initialize(evaluator, tokens)
          @evaluator = evaluator
          @tokens = evaluator.normalize_tokens(tokens)
          @index = 0
        end

        def parse
          result = parse_logic
          evaluator.unsupported(current) unless eof?

          result
        end

        private

        attr_reader :evaluator, :tokens

        # logic1 ladder, loosest first: equivalence, implies
        # (right-associative), or, xor, and, not; each operand is a relation.
        # Backends without connectives report connective nil and never enter
        # the logic levels.
        def parse_logic
          parse_equivalence
        end

        def parse_equivalence
          result = parse_implication
          while connective?(:iff)
            operator = next_token
            result = evaluator.logic(operator, result, parse_implication)
          end
          result
        end

        def parse_implication
          result = parse_disjunction
          if connective?(:implies)
            operator = next_token
            result = evaluator.logic(operator, result, parse_implication)
          end
          result
        end

        def parse_disjunction
          fold_connective(:or) { fold_connective(:xor) { fold_connective(:and) { parse_negation } } }
        end

        def fold_connective(kind)
          result = yield
          while connective?(kind)
            operator = next_token
            result = evaluator.logic(operator, result, yield)
          end
          result
        end

        def parse_negation
          return parse_relation unless !eof? && evaluator.negation?(current)

          advance
          evaluator.logic_not(parse_negation)
        end

        def connective?(kind)
          !eof? && evaluator.connective(current) == kind
        end

        def parse_relation
          result = parse_additive
          while evaluator.relation_operator?(current)
            operator = next_token
            result = evaluator.relation(operator, result, parse_additive)
          end
          result
        end

        def parse_additive
          result = parse_multiplicative
          loop do
            if take?(:plus_operator?)
              result = evaluator.add(result, parse_multiplicative)
            elsif take?(:minus_operator?)
              result = evaluator.subtract(result, parse_multiplicative)
            else
              break result
            end
          end
        end

        def parse_multiplicative
          result = parse_unary
          loop do
            if take?(:multiply_operator?)
              result = evaluator.multiply(result, parse_unary, implicit: false)
            elsif take?(:divide_operator?)
              result = evaluator.divide(result, parse_unary)
            elsif implicit_multiplication?
              result = evaluator.multiply(result, parse_power, implicit: true)
            else
              break result
            end
          end
        end

        def parse_unary
          if take?(:plus_operator?)
            evaluator.positive(parse_unary)
          elsif take?(:minus_operator?)
            negated_unary
          else
            parse_power
          end
        end

        # Unary minus binds tighter than `mod`, so `-7 mod 3` negates the
        # dividend, not the result: `(-7) mod 3 == 2`, not `-(7 mod 3)`.
        def negated_unary
          return evaluator.negated_mod(next_token) if current.is_a?(Function::Mod)

          evaluator.negate(parse_unary)
        end

        # Chained powers evaluate left-to-right, matching the left-nested
        # trees parsers build for chains like `2^3^2`.
        def parse_power
          result = parse_operand
          result = evaluator.power(result, parse_exponent) while take?(:power_operator?)
          result
        end

        def parse_exponent
          if take?(:plus_operator?)
            evaluator.positive(parse_exponent)
          elsif take?(:minus_operator?)
            negated_exponent
          else
            parse_operand
          end
        end

        def negated_exponent
          return evaluator.negated_mod(next_token) if current.is_a?(Function::Mod)

          evaluator.negate(parse_exponent)
        end

        def parse_operand
          evaluator.unsupported("empty expression") if eof?
          return parse_group if open_paren?(current)

          node = next_token
          return bind_argument(node) if next_argument?(node)
          return bind_log_argument(node) if log_argument?(node)

          node = bind_nary_body(node) if nary_body?(node)
          evaluator.evaluate_operand(node)
        end

        # A non-close token before the close paren is reported as itself;
        # "unmatched parenthesis" is reserved for true end-of-input.
        def parse_group
          advance
          result = parse_logic
          evaluator.unsupported(current || "unmatched parenthesis") unless close_paren?(current)

          advance
          evaluator.group(result)
        end

        # Unary functions and `log` parse separately from their argument in
        # some syntaxes; both bind the following fenced group.
        def next_argument?(node)
          node.is_a?(Function::UnaryFunction) && node.parameter_one.nil? &&
            current.is_a?(Function::Fenced)
        end

        def bind_argument(node)
          evaluator.evaluate_node(node.class.new(next_token))
        end

        # MathML/OMML n-ary Sum/Prod carry their bounds but leave the body as
        # the following sibling token; AsciiMath binds a single operand as the
        # body, so we match by adopting the next operand as parameter_three.
        def nary_body?(node)
          evaluator.nary_function?(node) &&
            node.parameter_three.nil? &&
            !eof? && operand_start?(current)
        end

        # The body is a single following operand; if that operand is itself a
        # sibling-body Sum/Prod (e.g. nested MathML `sum sum …`), complete it
        # recursively so the inner body binds too.
        def bind_nary_body(node)
          body = next_token
          body = bind_nary_body(body) if nary_body?(body)
          node.class.new(node.parameter_one, node.parameter_two, body)
        end

        def log_argument?(node)
          node.is_a?(Function::Log) && current.is_a?(Function::Fenced)
        end

        def bind_log_argument(node)
          evaluator.log_argument(node, next_token)
        end

        # Adjacent operands multiply by juxtaposition (`2a`, `2(a+b)`), except
        # two adjacent numeric literals, which usually indicate a split number
        # literal. Signs are never consumed implicitly.
        def implicit_multiplication?
          operand_start?(current) &&
            !(current.is_a?(Number) && tokens[@index - 1].is_a?(Number))
        end

        def operand_start?(node)
          return false if node.nil? || node.operator? || evaluator.relation_operator?(node) ||
            evaluator.logic_operator?(node)

          !close_paren?(node)
        end

        def take?(predicate)
          return false if eof? || !current.public_send(predicate)

          advance
          true
        end

        def next_token
          token = current
          advance
          token
        end

        def open_paren?(node)
          node&.open?
        end

        def close_paren?(node)
          node&.close?
        end

        def current
          token = tokens[@index]
          evaluator.unsupported("malformed token") unless token.nil? || token.is_a?(Core)

          token
        end

        def advance
          @index += 1
        end

        def eof?
          @index >= tokens.length
        end
      end
    end
  end
end
