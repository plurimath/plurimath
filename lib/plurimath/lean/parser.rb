# frozen_string_literal: true

module Plurimath
  class Lean
    # Recursive-descent parser for the Lean statement subset
    # (docs/proof-interchange.adoc). It reads imports, namespaces and
    # theorem/lemma/def/abbrev/example declarations into Statement nodes, or a
    # bare expression into Formula nodes. Precedence follows Lean's:
    # ↔ < → < ∨ < ∧ < ¬ < relations < + - < * / < ^ < application.
    class Parser
      BOUNDARY = Plurimath.shareable(%w[
        theorem lemma def abbrev example import namespace section end open
        variable universe set_option private protected noncomputable unsafe
        partial axiom opaque instance structure inductive class
      ].freeze)
      MODIFIERS = Plurimath.shareable(%w[private protected noncomputable unsafe partial].freeze)
      BRACKETS = Plurimath.shareable({
        "(" => [:explicit, ")"],
        "{" => [:implicit, "}"],
        "{{" => [:strict_implicit, "}}"],
        "⦃" => [:strict_implicit, "⦄"],
        "[" => [:instance, "]"],
      }.freeze)
      TYPE_IDENTIFIERS = Plurimath.shareable(%w[Nat Int Rat Real Complex Prop Type Sort ℕ ℤ ℚ ℝ ℂ].freeze)
      BINDER_KEYWORDS = Plurimath.shareable(%w[∀ forall ∃ exists fun λ].freeze)

      def initialize(text)
        @text = text.to_s
        @tokens = Lexer.new(@text).tokenize
        @index = 0
        @namespace_stack = []
        @decl_column = 0
      end

      def parse
        parse_document
      end

      # Parses exactly one expression and rejects trailing tokens.
      def parse_expression_only
        expression = parse_expression
        error("unexpected token #{current.text.inspect}") unless eof?
        expression
      end

      private

      def parse_document
        statements = []
        imports = []
        loop do
          skip_modifiers
          break if eof?

          token = current
          case token.text
          when "import"
            error("import after a declaration") unless statements.empty?
            imports.concat(parse_import)
          when "namespace"
            advance
            @namespace_stack << [:namespace, parse_qualified_ident]
          when "section"
            advance
            advance if current.kind == :ident
            @namespace_stack << [:section, nil]
          when "end"
            advance
            advance if current.kind == :ident
            @namespace_stack.pop
          when "open", "variable", "universe", "set_option", "#"
            skip_line
          when "theorem", "lemma", "def", "abbrev", "example"
            namespace = current_namespace
            statement = parse_declaration
            statement.imports = imports.dup if statements.empty? && imports.any?
            statement.namespace = namespace
            statements << statement
          else
            error("unexpected token #{token.text.inspect} after a declaration") if statements.any?
            return parse_expression_only
          end
        end
        error("no declaration found") if statements.empty?
        Math::Formula.new(statements)
      end

      def parse_import
        advance
        names = []
        while current.kind == :ident
          names << current.text
          advance
          break if eof? || current.first_on_line
        end
        error("expected a module name after import") if names.empty?
        names
      end

      def parse_qualified_ident
        error("expected an identifier") unless current.kind == :ident
        text = current.text
        advance
        text
      end

      def skip_modifiers
        loop do
          if MODIFIERS.include?(current.text)
            advance
          elsif check?("@")
            skip_attribute
          else
            break
          end
        end
      end

      def skip_attribute
        advance
        return unless check?("[")

        depth = 0
        loop do
          break if eof?

          depth += 1 if check?("[")
          depth -= 1 if check?("]")
          advance
          break if depth.zero?
        end
      end

      def skip_line
        advance
        advance until eof? || current.first_on_line
      end

      def current_namespace
        names = @namespace_stack.filter_map do |kind, name|
          name if kind == :namespace
        end
        names.empty? ? nil : names.join(".")
      end

      def parse_declaration
        start_token = current
        @decl_column = start_token.column
        kind = start_token.text.to_sym
        advance
        name = parse_declaration_name(kind)
        binders = []
        binders << parse_binder_group while binder_open?(current)
        statement = parse_declaration_statement
        body, definition = parse_declaration_body(kind)
        Statement.new(kind, name, binders, statement,
                      body: body, definition: definition)
      end

      def parse_declaration_name(kind)
        return nil if kind == :example || current.kind != :ident

        name = current.text
        advance
        name
      end

      def parse_declaration_statement
        return nil unless check?(":")

        advance
        formula_node(parse_expression)
      end

      def parse_declaration_body(kind)
        return [nil, nil] unless check?(":=")

        advance
        raw = capture_body
        definition = parse_definition(kind, raw)
        [raw, definition]
      end

      def capture_body
        body_start = current.start
        boundary = find_body_boundary
        raw = @text[body_start...@tokens[boundary].start].to_s.strip
        @index = boundary
        raw.empty? ? nil : raw
      end

      def find_body_boundary
        index = @index
        while index < @tokens.length
          token = @tokens[index]
          break if token.kind == :eof
          if token.first_on_line && token.column <= @decl_column &&
              boundary_token?(token.text)
            break
          end

          index += 1
        end
        index
      end

      def boundary_token?(text)
        BOUNDARY.include?(text) || text == "@" || text == "#"
      end

      def parse_definition(kind, raw)
        return nil unless %i[def abbrev].include?(kind) && raw

        Parser.new(raw).parse_expression_only
      rescue ParseError
        nil
      end

      def parse_expression
        parse_binder_expression
      end

      def parse_binder_expression
        case current.text
        when "∀", "forall"
          parse_quantifier(:forall, ",")
        when "∃", "exists"
          parse_quantifier(:exists, ",")
        when "fun", "λ"
          parse_quantifier(:lambda, "=>")
        else
          parse_iff
        end
      end

      def parse_quantifier(kind, stop)
        advance
        binders = parse_quantifier_binders(stop)
        expect(stop, "expected #{stop.inspect} after the #{kind} binders")
        body = formula_node(parse_expression)
        Quantifier.new(kind, binders, body)
      end

      def parse_quantifier_binders(stop)
        binders = []
        until check?(stop) || eof?
          if binder_open?(current)
            binders << parse_binder_group
          elsif current.kind == :ident
            binders << parse_bare_binder
          else
            error("expected a binder, found #{current.text.inspect}")
          end
        end
        binders
      end

      def parse_bare_binder
        names = []
        while current.kind == :ident
          names << current.text
          advance
        end
        type = parse_binder_type
        Binder.new(:bare, names, type)
      end

      def parse_binder_type
        return nil unless check?(":")

        advance
        formula_node(parse_expression)
      end

      def binder_open?(token)
        BRACKETS.key?(token.text)
      end

      def parse_binder_group
        open_token = current
        bracket, close = BRACKETS.fetch(open_token.text)
        advance
        if bracket == :instance && !binder_names_followed_by_colon?
          type = formula_node(parse_expression)
          expect(close, "expected #{close.inspect} to close the binder")
          return Binder.new(:instance, [], type)
        end
        names = []
        while current.kind == :ident
          names << current.text
          advance
        end
        type = parse_binder_type
        expect(close, "expected #{close.inspect} to close the binder")
        Binder.new(bracket, names, type)
      end

      # `[inst : Class α]` names an instance; `[Class α]` is anonymous.
      def binder_names_followed_by_colon?
        offset = 0
        offset += 1 while @tokens[@index + offset]&.kind == :ident
        offset.positive? && @tokens[@index + offset]&.text == ":"
      end

      def parse_iff
        left = parse_implies
        while check?("↔") || check?("<->")
          advance
          left = combine(left, Math::Symbols::Leftrightarrow.new, parse_implies)
        end
        left
      end

      def parse_implies
        left = parse_disjunction
        return left unless check?("→") || check?("->")

        advance
        right = binder_start? ? parse_binder_expression : parse_implies
        combine(left, Math::Symbols::Rightarrow.new, right)
      end

      def parse_disjunction
        left = parse_conjunction
        while check?("∨") || check?("\\/")
          advance
          left = combine(left, Math::Symbols::Lor.new, parse_conjunction)
        end
        left
      end

      def parse_conjunction
        left = parse_negation
        while check?("∧") || check?("/\\")
          advance
          left = combine(left, Math::Symbols::Land.new, parse_negation)
        end
        left
      end

      def parse_negation
        if check?("¬")
          advance
          return Math::Formula.new([Math::Symbols::Lnot.new] +
                                   nodes_of(parse_negation))
        end
        parse_relation
      end

      def parse_relation
        left = parse_additive
        loop do
          symbol = relation_symbol(current.text)
          break unless symbol

          advance
          left = combine(left, symbol, parse_additive)
        end
        left
      end

      def relation_symbol(text)
        case text
        when "=" then Math::Symbols::Equal.new
        when "≠", "!=" then Math::Symbols::Ne.new
        when "<" then Math::Symbols::Less.new
        when ">" then Math::Symbols::Greater.new
        when "≤", "<=" then Math::Symbols::Leq.new
        when "≥", ">=" then Math::Symbols::Geq.new
        when "∈" then Math::Symbols::In.new
        end
      end

      def parse_additive
        left = parse_multiplicative
        loop do
          symbol = additive_symbol
          break unless symbol

          advance
          left = combine(left, symbol, parse_multiplicative)
        end
        left
      end

      def additive_symbol
        return Math::Symbols::Plus.new if check?("+")
        return Math::Symbols::Minus.new if check?("-")

        nil
      end

      def parse_multiplicative
        left = parse_unary
        loop do
          symbol = multiplicative_symbol
          break unless symbol

          advance
          left = combine(left, symbol, parse_unary)
        end
        left
      end

      def multiplicative_symbol
        return Math::Symbols::Cdot.new if check?("*")
        return Math::Symbols::Slash.new if check?("/")

        nil
      end

      def parse_unary
        if check?("-")
          advance
          return Math::Formula.new([Math::Symbols::Minus.new] +
                                   nodes_of(parse_unary))
        end
        parse_power
      end

      def parse_power
        left = parse_application
        return left unless check?("^")

        advance
        right = check?("-") ? parse_unary : parse_power
        Math::Function::Power.new(node_of(left), node_of(right))
      end

      def parse_application
        head = parse_atom
        arguments = []
        while atom_start?(current)
          arguments << parse_atom
        end
        return head if arguments.empty?

        Application.new(node_of(head), arguments.map { |argument| node_of(argument) })
      end

      def atom_start?(token)
        return false if token.nil?
        return true if %i[ident number string char].include?(token.kind)

        token.text == "("
      end

      def binder_start?
        BINDER_KEYWORDS.include?(current.text)
      end

      def parse_atom
        token = current
        case token.kind
        when :number
          advance
          Math::Number.new(token.text)
        when :string
          advance
          Math::Function::Text.new(unescape_string(token.text))
        when :char
          advance
          Math::Function::Text.new(unescape_char(token.text))
        when :ident
          parse_identifier_atom
        else
          parse_symbol_atom(token)
        end
      end

      def parse_identifier_atom
        token = current
        advance
        if token.text == "Type" && check?("*")
          advance
          return TypeName.new(:type)
        end
        if TYPE_IDENTIFIERS.include?(token.text)
          TypeName.new(token.text)
        else
          Math::Symbols::Symbol.new(token.text)
        end
      end

      def parse_symbol_atom(token)
        return parse_paren_expression if token.text == "("

        error("expected an expression, found #{token.text.inspect}")
      end

      def parse_paren_expression
        expect("(")
        if check?(")")
          advance
          return Math::Function::Fenced.new(
            Math::Symbols::Paren::Lround.new, [],
            Math::Symbols::Paren::Rround.new
          )
        end
        contents = nodes_of(parse_expression)
        if check?(":")
          advance
          contents += [Math::Symbols::Mathcolon.new] +
            nodes_of(parse_expression)
        end
        expect(")", "expected ')' to close the parenthesized expression")
        Math::Function::Fenced.new(
          Math::Symbols::Paren::Lround.new, contents,
          Math::Symbols::Paren::Rround.new
        )
      end

      def combine(left, operator, right)
        Math::Formula.new(nodes_of(left) + [operator] + nodes_of(right))
      end

      def nodes_of(value)
        value.is_a?(Math::Formula) ? value.value : [value]
      end

      def formula_node(value)
        value.is_a?(Math::Formula) ? value : Math::Formula.new([value])
      end

      def node_of(value)
        return value unless value.is_a?(Math::Formula)

        value.value.size == 1 ? value.value.first : value
      end

      def unescape_string(text)
        text[1...-1].gsub(/\\(.)/) do
          case Regexp.last_match(1)
          when "n" then "\n"
          when "t" then "\t"
          else Regexp.last_match(1)
          end
        end
      end

      def unescape_char(text)
        text[1...-1].sub(/\A\\(.)\z/, '\1')
      end

      def current
        @tokens[@index]
      end

      def eof?
        current.kind == :eof
      end

      def check?(text)
        current.text == text
      end

      def advance
        @index += 1 unless eof?
      end

      def expect(text, detail = nil)
        return advance if check?(text)

        error(detail || "expected #{text.inspect}, found #{current.text.inspect}")
      end

      def error(detail)
        raise ParseError.new(@text, detail, char_offset: current.start)
      end
    end
  end
end
