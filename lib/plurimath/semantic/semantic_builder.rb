# frozen_string_literal: true

module Plurimath
  module Semantic
    # Lowers a Plurimath formula to the canonical semantic term tree.
    #
    # The precedence ladder (loosest to tightest) matches
    # Math::Evaluation::ExpressionParser for the operators both handle:
    #
    #   implies/iff -> or/xor/and -> not -> relations -> union
    #   -> intersect -> additive -> multiplicative -> unary -> power -> operand
    #
    # Declared normalizations, and nothing else, happen here:
    #
    # * symbol identity is the canonical UnicodeMath glyph;
    # * juxtaposed operands multiply (`2a`, `a b`, `f(x)`);
    # * `\frac{a}{b}` and `a/b` both lower to `divide(a, b)`, and a binomial
    #   `\binom` (a Frac carrying options[:choose]) to `binomial`;
    # * grouping parentheses that only group are dropped; other delimiters
    #   stay as `fence(open, body, close)` terms;
    # * a function with no bound argument adopts the following operand
    #   (MathML function application, `\log_2 x`, `\sum` with a sibling body);
    # * with alpha-equivalence, bound variables are renamed to positional
    #   placeholders (`$0`, `$1`, ...) in sum/prod/n-ary bodies, integral
    #   differentials, limit bodies and lambda expressions;
    # * the profile's associative/commutative operators flatten and sort;
    # * with unit normalization, Unitsml nodes take their UnitsML identity.
    #
    # A token list the ladder cannot read as one expression becomes a
    # `row(...)` sequence term rather than an approximate guess.
    class SemanticBuilder
      class Abort < StandardError
      end
      private_constant :Abort

      Fence = Struct.new(:open, :body, :close) do
        def initialize(open, body, close)
          super(open.to_s.freeze, body.freeze, close.to_s.freeze)
          freeze
        end
      end

      SPACING_GLYPHS = [
        ",", " ", "\u00A0", "\u2000", "\u2001", "\u2002", "\u2003",
        "\u2004", "\u2005", "\u2006", "\u2007", "\u2008", "\u2009",
        "\u200A", "\u202F", "\u205F"
      ].freeze
      SEPARATOR_GLYPHS = [",", ";", "&"].freeze
      DIFFERENTIAL_GLYPHS = ["d", "\u2145", "\u2146", "\u1D437", "\u1D451"].freeze
      IDENTIFIER = /\A\p{L}[\p{L}\p{N}_']*\z/
      DECLARATION_RELATIONS = %w[eq in to mapsto].freeze

      def initialize(profile)
        @profile = profile
        @alpha = profile.alpha_equivalence?
        @units = profile.units?
      end

      def alpha?
        @alpha
      end

      def call(formula)
        nodes = formula.is_a?(Math::Formula) ? formula.value : [formula]
        build_row(Array(nodes), {})
      end

      # --- Token preprocessing ---------------------------------------------

      def build_row(nodes, scope)
        tokens = preprocess(Array(nodes), scope)
        return Term.sequence([], name: "row") if tokens.empty?

        RowParser.new(self, tokens, scope).parse_row
      end

      def fallback_row(nodes, scope)
        Term.sequence(Array(nodes).map { |node| lower(node, scope) },
                      name: "row")
      end

      # --- Term builders ----------------------------------------------------

      def symbol_term(node, scope)
        glyph = ModelReader.symbol_glyph(node)
        return scope[glyph] if @alpha && scope.key?(glyph)

        Term.symbol(glyph)
      end

      def apply_binary(name, left, right)
        args = [left, right]
        if @profile.associative?(name)
          args = args.flat_map do |arg|
            arg.call? && arg.name == name ? arg.args : [arg]
          end
        end
        args = args.sort_by(&:sort_key) if @profile.commutative?(name)
        Term.call(name, args)
      end

      def apply_unary(name, arg)
        Term.call(name, [arg])
      end

      def fence_term(open, inner, close)
        if round_parens?(open, close) && !inner.fallback_row?
          return inner
        end

        Term.call("fence", [Term.symbol(open), inner, Term.symbol(close)],
                  roles: %i[open body close])
      end

      def lower(node, scope, lookahead = nil)
        return unit_term(node) if ModelReader.unitsml_node?(node)

        case node
        when nil then Term.absent
        when Term then node
        when Fence then fence_marker_term(node, scope)
        when ::Array then build_row(node, scope)
        when String then Term.text(ModelReader.normalize_text(node))
        when Math::Formula then build_row(Array(node.value), scope)
        when Math::Number then Term.number(ModelReader.number_literal(node))
        when Math::Symbols::Symbol then symbol_term(node, scope)
        when Math::Function::Intent, Math::Function::Arg
          lower(node.parameter_one, scope)
        when Math::Function::Text then text_term(node, scope)
        when Math::Function::Frac then frac_term(node, scope)
        when Math::Function::Power then power_term(node, scope)
        when Math::Function::Base then base_term(node, scope)
        when Math::Function::PowerBase then power_base_term(node, scope)
        when Math::Function::Sqrt
          Term.call("sqrt", [lower(node.parameter_one, scope)],
                    roles: %i[radicand])
        when Math::Function::Root then root_term(node, scope)
        when Math::Function::Mod then mod_term(node, scope)
        when Math::Function::Log then log_term(node, scope, lookahead)
        when Math::Function::Sum, Math::Function::Prod
          sum_term(node, scope, lookahead)
        when Math::Function::Int, Math::Function::Oint
          int_term(node, scope, lookahead)
        when Math::Function::Nary then nary_term(node, scope, lookahead)
        when Math::Function::Lim, Math::Function::Liminf,
             Math::Function::Limsup
          lim_term(node, scope, lookahead)
        when Math::Function::Fenced then lower_fenced(node, scope)
        when Math::Function::UnaryFunction
          unary_term(node, scope, lookahead)
        else generic_term(node, scope)
        end
      end

      # --- Symbol and unit helpers ------------------------------------------

      # The glyph of a plain symbol or an OMML letter run, or nil.
      def plain_symbol_glyph(token)
        case token
        when Math::Symbols::Symbol
          return nil if ModelReader.openmath_symbol?(token)

          glyph = ModelReader.symbol_glyph(token)
          glyph.empty? ? nil : glyph
        when Math::Function::Text
          text = ModelReader.text_value(token)
          if ModelReader.text_lang(token) == :omml &&
              text.match?(/\A\p{L}\z/)
            text
          end
        end
      end

      def variable_symbol?(token)
        glyph = plain_symbol_glyph(token)
        return false if glyph.nil?
        return false unless IDENTIFIER.match?(glyph)
        return false if Operators.operator_name(glyph)
        return false if token.respond_to?(:open?) &&
          (token.open? || token.close?)

        true
      end

      def differential_symbol?(token)
        glyph = plain_symbol_glyph(token)
        !glyph.nil? && DIFFERENTIAL_GLYPHS.include?(glyph)
      end

      def fence_marker_term(marker, scope)
        fence_term(marker.open, build_row(marker.body, scope), marker.close)
      end

      private

      def text_term(node, scope)
        text = ModelReader.text_value(node)
        if ModelReader.text_lang(node) == :omml &&
            text.match?(/\A\p{L}\z/)
          return @alpha && scope.key?(text) ? scope[text] : Term.symbol(text)
        end

        Term.text(text)
      end

      def unit_term(node)
        identity = if @units
                     Units.identity(node.text.to_s)
                   else
                     Units.raw_identity(node)
                   end
        Term.unit(identity)
      end

      def frac_term(node, scope)
        options = node.respond_to?(:options) ? node.options : nil
        head = options.is_a?(Hash) && options.key?(:choose) ? "binomial" : "divide"
        Term.call(head,
                  [lower(node.parameter_one, scope),
                   lower(node.parameter_two, scope)],
                  roles: %i[numerator denominator])
      end

      def power_term(node, scope)
        Term.call("power",
                  [lower(node.parameter_one, scope),
                   lower(node.parameter_two, scope)],
                  roles: %i[base exponent])
      end

      def base_term(node, scope)
        Term.call("subscript",
                  [lower(node.parameter_one, scope),
                   lower(node.parameter_two, scope)],
                  roles: %i[base subscript])
      end

      def power_base_term(node, scope)
        Term.call("subsup",
                  [lower(node.parameter_one, scope),
                   lower(node.parameter_two, scope),
                   lower(node.parameter_three, scope)],
                  roles: %i[base subscript superscript])
      end

      def root_term(node, scope)
        Term.call("root",
                  [lower(node.parameter_two, scope),
                   lower(node.parameter_one, scope)],
                  roles: %i[radicand index])
      end

      def mod_term(node, scope)
        Term.call("mod",
                  [lower(node.parameter_one, scope),
                   lower(node.parameter_two, scope)],
                  roles: %i[dividend divisor])
      end

      def log_term(node, scope, lookahead)
        argument = if lookahead&.operand_follows?
                     lookahead.adopt_primary(scope)
                   else
                     Term.absent
                   end
        Term.call("log",
                  [lower(node.parameter_one, scope),
                   lower(node.parameter_two, scope), argument],
                  roles: %i[base exponent argument])
      end

      def unary_term(node, scope, lookahead)
        head = ModelReader.class_id(node.class)
        arg_node = node.parameter_one
        argument = if arg_node.nil?
                     adopt_or_absent(lookahead, scope)
                   else
                     lower(arg_node, scope)
                   end
        Term.call(head, [argument], roles: %i[argument])
      end

      def sum_term(node, scope, lookahead)
        head = ModelReader.class_id(node.class)
        sub_raw = node.parameter_one
        sup_raw = node.parameter_two
        body_raw = node.parameter_three
        inner = binder_scope(scope, sub_raw)
        sub = lower(sub_raw, inner)
        sup = lower(sup_raw, scope)
        body = if body_raw.nil?
                 adopt_or_absent(lookahead, inner)
               else
                 lower(body_raw, inner)
               end
        Term.call(head, [sub, sup, body],
                  roles: %i[subscript superscript body])
      end

      def nary_term(node, scope, lookahead)
        operator = node.parameter_one
        glyph = if operator.is_a?(Math::Symbols::Symbol)
                  ModelReader.symbol_glyph(operator)
                else
                  ""
                end
        head = Operators.binder_head(glyph)
        sub_raw = node.parameter_two
        sup_raw = node.parameter_three
        body_raw = node.parameter_four
        inner = binder_scope(scope, sub_raw)
        sub = lower(sub_raw, inner)
        sup = lower(sup_raw, scope)
        body = if body_raw.nil?
                 adopt_or_absent(lookahead, inner)
               else
                 lower(body_raw, inner)
               end
        if head
          return Term.call(head, [sub, sup, body],
                           roles: %i[subscript superscript body])
        end

        Term.call("nary", [lower(operator, scope), sub, sup, body],
                  roles: %i[operator subscript superscript body])
      end

      def int_term(node, scope, lookahead)
        head = node.is_a?(Math::Function::Oint) ? "oint" : "int"
        body = if node.parameter_three.nil?
                 adopt_or_absent(lookahead, scope)
               else
                 lower(node.parameter_three, scope)
               end
        Term.call(head,
                  [lower(node.parameter_one, scope),
                   lower(node.parameter_two, scope), body],
                  roles: %i[lower upper integrand])
      end

      def lim_term(node, scope, lookahead)
        head = ModelReader.class_id(node.class)
        sub_raw = node.parameter_one
        inner = binder_scope(scope, sub_raw)
        body = lookahead ? lookahead.parse_rest(inner) : Term.absent
        Term.call(head,
                  [lower(sub_raw, inner), lower(node.parameter_two, scope),
                   body],
                  roles: %i[subscript superscript body])
      end

      def adopt_or_absent(lookahead, scope)
        if lookahead&.operand_follows?
          lookahead.adopt_primary(scope)
        else
          Term.absent
        end
      end

      # Extends +scope+ with the variable a binder declares in its subscript.
      def binder_scope(scope, sub_raw)
        return scope unless @alpha

        name = declaration_name(sub_raw)
        return scope unless name

        scope.merge(name => Term.bound(scope.length))
      end

      def declaration_name(raw)
        nodes = raw_nodes(raw)
        return nil if nodes.empty?

        first = nodes.first
        return nil unless variable_symbol?(first)

        name = plain_symbol_glyph(first)
        return name if nodes.length == 1

        relation = relation_name(nodes[1])
        return nil unless relation && DECLARATION_RELATIONS.include?(relation)

        name
      end

      def relation_name(node)
        glyph = plain_symbol_glyph(node)
        return nil if glyph.nil?

        name = Operators.operator_name(glyph)
        name if name && Operators.relation?(name)
      end

      def raw_nodes(raw)
        nodes = case raw
                when Math::Formula then Array(raw.value)
                when ::Array then raw
                when nil then []
                else [raw]
                end
        while nodes.length == 1 &&
            (nodes.first.is_a?(Math::Formula) ||
             nodes.first.is_a?(::Array))
          nodes = nodes.first.is_a?(Math::Formula) ? Array(nodes.first.value) : nodes.first
        end
        nodes
      end

      def lower_fenced(node, scope)
        open = glyph_of(node.parameter_one, "(")
        close = glyph_of(node.parameter_three, ")")
        body = case node.parameter_two
               when ::Array then node.parameter_two
               when nil then []
               else [node.parameter_two]
               end
        fence_term(open, build_row(body, scope), close)
      end

      def glyph_of(symbol, default)
        return default if symbol.nil?
        return ModelReader.symbol_glyph(symbol) if symbol.is_a?(Math::Symbols::Symbol)

        value = ModelReader.glyph_value(symbol)
        value.empty? ? default : value
      end

      def round_parens?(open, close)
        ["(", "\uFF08"].include?(open) &&
          [")", "\uFF09"].include?(close)
      end

      def generic_term(node, scope)
        fields = ModelReader.fields(node)
        args = fields.map do |field|
          value = node.public_send(field)
          if value.is_a?(::Array)
            Term.sequence(value.map { |item| lower(item, scope) })
          else
            lower(value, scope)
          end
        end
        Term.call(ModelReader.class_id(node.class), args,
                  roles: fields.map(&:to_sym))
      end

      # --- Preprocessing ----------------------------------------------------

      def preprocess(nodes, scope)
        tokens = strip_invisible_application(nodes)
        tokens = rewrite_fences(tokens)
        collapse_integrals(tokens, scope)
      end

      def strip_invisible_application(nodes)
        nodes.reject do |node|
          node.is_a?(Math::Symbols::Symbol) &&
            ModelReader.symbol_glyph(node) == "\u2061"
        end
      end

      def rewrite_fences(tokens)
        result = []
        index = 0
        while index < tokens.length
          token = tokens[index]
          if left_fence?(token)
            close_index = matching_right_fence(tokens, index)
            if close_index
              body = rewrite_fences(tokens[(index + 1)...close_index])
              result << Fence.new(
                glyph_of(token.parameter_one, "("), body,
                glyph_of(tokens[close_index].parameter_one, ")")
              )
              index = close_index + 1
              next
            end
          end
          result << token
          index += 1
        end
        result
      end

      def matching_right_fence(tokens, start)
        depth = 0
        index = start + 1
        while index < tokens.length
          token = tokens[index]
          if left_fence?(token)
            depth += 1
          elsif right_fence?(token)
            return index if depth.zero?

            depth -= 1
          end
          index += 1
        end
        nil
      end

      def left_fence?(token)
        token.is_a?(Math::Function::Left)
      end

      def right_fence?(token)
        token.is_a?(Math::Function::Right)
      end

      def collapse_integrals(tokens, scope)
        result = []
        index = 0
        while index < tokens.length
          token = tokens[index]
          if integral_node?(token)
            absorbed = absorb_integral(tokens, index, scope)
            if absorbed
              term, next_index = absorbed
              result << term
              index = next_index
              next
            end
          end
          result << token
          index += 1
        end
        result
      end

      def integral_node?(node)
        node.is_a?(Math::Function::Int) || node.is_a?(Math::Function::Oint)
      end

      # Absorbs an integral's differential notation (`d x`, `ⅅ x`, or a
      # nested `d x` row token) into the integral binder. The differential's
      # variable is the bound variable; with alpha-equivalence it is renamed
      # to a placeholder in the integrand.
      def absorb_integral(tokens, index, scope)
        node = tokens[index]
        if node.parameter_three
          absorb_bodied_integral(tokens, index, scope, node)
        else
          absorb_bodyless_integral(tokens, index, scope, node)
        end
      end

      def absorb_bodied_integral(tokens, index, scope, node)
        j = index + 1
        while j < tokens.length
          token = tokens[j]
          break if boundary_token?(token)

          if spacing_token?(token)
            j += 1
            next
          end
          found = differential_here(tokens, j)
          break unless found

          var, end_index = found
          inner = @alpha ? scope.merge(var => Term.bound(scope.length)) : scope
          integrand = lower(node.parameter_three, inner)
          return [integral_term_from(node, scope, integrand), end_index]
        end
        nil
      end

      def absorb_bodyless_integral(tokens, index, scope, node)
        pending = []
        j = index + 1
        while j < tokens.length
          token = tokens[j]
          break if boundary_token?(token)

          if spacing_token?(token)
            j += 1
            next
          end
          found = differential_here(tokens, j)
          if found
            var, end_index = found
            inner = @alpha ? scope.merge(var => Term.bound(scope.length)) : scope
            integrand = if pending.empty?
                          Term.absent
                        else
                          build_row(pending, inner)
                        end
            return [integral_term_from(node, scope, integrand), end_index]
          end
          pending << token
          j += 1
        end
        nil
      end

      def integral_term_from(node, scope, integrand)
        head = node.is_a?(Math::Function::Oint) ? "oint" : "int"
        Term.call(head,
                  [lower(node.parameter_one, scope),
                   lower(node.parameter_two, scope), integrand],
                  roles: %i[lower upper integrand])
      end

      def differential_here(tokens, index)
        token = tokens[index]
        if token.is_a?(Math::Formula) || token.is_a?(::Array)
          nodes = token.is_a?(Math::Formula) ? Array(token.value) : token
          nodes = nodes.reject { |node| spacing_token?(node) }
          if nodes.length == 2 && differential_symbol?(nodes[0]) &&
              variable_symbol?(nodes[1])
            return [plain_symbol_glyph(nodes[1]), index + 1]
          end

          return nil
        end
        return nil unless differential_symbol?(token)

        cursor = index + 1
        cursor += 1 while spacing_token?(tokens[cursor])
        following = tokens[cursor]
        return nil unless variable_symbol?(following)

        [plain_symbol_glyph(following), cursor + 1]
      end

      def spacing_token?(token)
        glyph = plain_symbol_glyph(token)
        !glyph.nil? && SPACING_GLYPHS.include?(glyph)
      end

      def boundary_token?(token)
        return true if token.is_a?(Term) || token.is_a?(Fence)
        return false unless token.is_a?(Math::Symbols::Symbol)

        return true if token.open? || token.close?

        !Operators.operator_name(ModelReader.symbol_glyph(token)).nil?
      end

      # --- Row parser -------------------------------------------------------

      # Recursive-descent parser over one row's preprocessed token list.
      class RowParser
        def initialize(builder, tokens, scope)
          @builder = builder
          @tokens = tokens
          @scope = scope
          @index = 0
        end

        def parse_row
          return Term.sequence([], name: "row") if @tokens.empty?

          start = @index
          begin
            term = parse_expression(@scope)
            return term if eof?
          rescue Abort
            nil
          end
          @index = start
          @builder.fallback_row(@tokens, @scope)
        end

        def operand_follows?
          operand_start?(current)
        end

        def adopt_primary(scope)
          return nil unless operand_follows?

          parse_primary(scope)
        end

        def parse_rest(scope)
          return Term.absent if @index >= @tokens.length

          rest = @tokens[@index..]
          @index = @tokens.length
          @builder.build_row(rest, scope)
        end

        private

        def parse_expression(scope)
          parse_implication(scope)
        end

        def parse_implication(scope)
          left = parse_disjunction(scope)
          name = current_operator_name
          return left unless ["implies", "iff"].include?(name)

          advance
          @builder.apply_binary(name, left, parse_implication(scope))
        end

        def parse_disjunction(scope)
          fold_connective("or") do
            fold_connective("xor") do
              fold_connective("and") { parse_negation(scope) }
            end
          end
        end

        def fold_connective(name)
          result = yield
          while operator?(name)
            advance
            result = @builder.apply_binary(name, result, yield)
          end
          result
        end

        def parse_negation(scope)
          if operator?("not")
            advance
            return @builder.apply_unary("not", parse_negation(scope))
          end
          parse_relation(scope)
        end

        def parse_relation(scope)
          result = parse_set_union(scope)
          while (name = current_operator_name)
            break unless Operators.relation?(name)

            advance
            result = @builder.apply_binary(name, result, parse_set_union(scope))
          end
          result
        end

        def parse_set_union(scope)
          result = parse_set_intersection(scope)
          while operator?("union")
            advance
            result = @builder.apply_binary("union", result,
                                           parse_set_intersection(scope))
          end
          result
        end

        def parse_set_intersection(scope)
          result = parse_additive(scope)
          while operator?("intersect")
            advance
            result = @builder.apply_binary("intersect", result,
                                           parse_additive(scope))
          end
          result
        end

        def parse_additive(scope)
          result = parse_multiplicative(scope)
          loop do
            if operator?("plus")
              advance
              result = @builder.apply_binary("plus", result,
                                             parse_multiplicative(scope))
            elsif operator?("minus")
              advance
              result = @builder.apply_binary("minus", result,
                                             parse_multiplicative(scope))
            else
              break
            end
          end
          result
        end

        def parse_multiplicative(scope)
          result = parse_unary(scope)
          loop do
            if operator?("cdot")
              advance
              result = @builder.apply_binary("cdot", result,
                                             parse_unary(scope))
            elsif operator?("times")
              advance
              result = @builder.apply_binary("times", result,
                                             parse_unary(scope))
            elsif operator?("divide")
              advance
              result = @builder.apply_binary("divide", result,
                                             parse_unary(scope))
            elsif implicit_multiplication?
              result = @builder.apply_binary("cdot", result,
                                             parse_power(scope))
            else
              break
            end
          end
          result
        end

        def implicit_multiplication?
          return false unless operand_follows?
          return false if current.is_a?(Math::Number) &&
            @tokens[@index - 1].is_a?(Math::Number)
          return false if unknown_infix_symbol?

          true
        end

        # A non-identifier symbol between two operands is not an implicit
        # multiplication: the row falls back to a sequence term instead of
        # guessing an operator the engine does not know.
        def unknown_infix_symbol?
          token = current
          return false unless token.is_a?(Math::Symbols::Symbol)
          return false if open_paren?(token) || close_paren?(token)

          glyph = ModelReader.symbol_glyph(token)
          return false if IDENTIFIER.match?(glyph)
          return false if Operators.operator_name(glyph)
          return false if SEPARATOR_GLYPHS.include?(glyph) ||
            SPACING_GLYPHS.include?(glyph)

          following = @tokens[@index + 1]
          !following.nil? && operand_start?(following)
        end

        def parse_unary(scope)
          if operator?("plus")
            advance
            return @builder.apply_unary("positive", parse_unary(scope))
          elsif operator?("minus")
            advance
            return @builder.apply_unary("negate", parse_unary(scope))
          end
          parse_power(scope)
        end

        def parse_power(scope)
          result = parse_primary(scope)
          while operator?("power")
            advance
            result = @builder.apply_binary("power", result,
                                           parse_exponent(scope))
          end
          result
        end

        def parse_exponent(scope)
          if operator?("plus")
            advance
            return @builder.apply_unary("positive", parse_exponent(scope))
          elsif operator?("minus")
            advance
            return @builder.apply_unary("negate", parse_exponent(scope))
          end
          parse_primary(scope)
        end

        def parse_primary(scope)
          token = current
          abort! if token.nil?
          abort! if close_paren?(token) && !open_paren?(token)

          if token.is_a?(Term)
            advance
            return token
          end
          if token.is_a?(Fence)
            advance
            return @builder.fence_marker_term(token, scope)
          end
          return parse_paren_group(scope) if open_paren?(token)

          if token.is_a?(Math::Symbols::Symbol)
            saved = @index
            bound = try_binder_prefix(scope)
            return bound if bound

            @index = saved
            advance
            return @builder.symbol_term(token, scope)
          end

          advance
          return Term.number(ModelReader.number_literal(token)) if
            token.is_a?(Math::Number)

          @builder.lower(token, scope, self)
        end

        def try_binder_prefix(scope)
          token = current
          return nil unless lambda_symbol?(token)

          advance
          variable = current
          return nil unless @builder.variable_symbol?(variable)

          name = @builder.plain_symbol_glyph(variable)
          advance
          return nil unless period_symbol?(current)

          advance
          inner = if @builder.alpha?
                    scope.merge(name => Term.bound(scope.length))
                  else
                    scope
                  end
          body = parse_rest(inner)
          Term.call("lambda", [body], roles: %i[body])
        end

        def parse_paren_group(scope)
          open_token = current
          open_glyph = ModelReader.symbol_glyph(open_token)
          advance
          start = @index
          begin
            inner = parse_expression(scope)
            if close_paren?(current)
              close_glyph = ModelReader.symbol_glyph(current)
              advance
              return @builder.fence_term(open_glyph, inner, close_glyph)
            end
          rescue Abort
            nil
          end

          @index = start
          body = []
          depth = 0
          close_glyph = nil
          while (token = current)
            opener = open_paren?(token)
            closer = close_paren?(token)
            if closer && !opener && depth.zero?
              close_glyph = ModelReader.symbol_glyph(token)
              advance
              break
            end
            if closer && !opener
              depth -= 1
            elsif opener && !closer
              depth += 1
            end
            body << token
            advance
          end
          abort! if close_glyph.nil?

          @builder.fence_term(open_glyph,
                              @builder.fallback_row(body, scope), close_glyph)
        end

        def lambda_symbol?(token)
          token.is_a?(Math::Symbols::Symbol) &&
            ModelReader.symbol_glyph(token) == "\u03BB"
        end

        def period_symbol?(token)
          token.is_a?(Math::Symbols::Symbol) &&
            ModelReader.symbol_glyph(token) == "."
        end

        def operator?(name)
          current_operator_name == name
        end

        def current_operator_name
          token = current
          return nil unless token.is_a?(Math::Symbols::Symbol)
          return nil if ModelReader.openmath_symbol?(token)

          Operators.operator_name(ModelReader.symbol_glyph(token))
        end

        def operand_start?(token)
          return false if token.nil?
          return true if token.is_a?(Term) || token.is_a?(Fence)

          if token.is_a?(Math::Symbols::Symbol)
            return true if open_paren?(token)
            return false if close_paren?(token)

            glyph = ModelReader.symbol_glyph(token)
            return false if Operators.operator_name(glyph)
            return false if SEPARATOR_GLYPHS.include?(glyph) ||
              SPACING_GLYPHS.include?(glyph)
            return false if glyph == "\u2061"

            return true
          end
          !(token.respond_to?(:close?) && token.close?)
        end

        def open_paren?(token)
          token.respond_to?(:open?) && token.open?
        end

        def close_paren?(token)
          token.respond_to?(:close?) && token.close?
        end

        def current
          @tokens[@index]
        end

        def advance
          @index += 1
        end

        def eof?
          @index >= @tokens.length
        end

        def abort!
          raise Abort
        end
      end
    end
  end
end
