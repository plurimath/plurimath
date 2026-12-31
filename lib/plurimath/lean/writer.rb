# frozen_string_literal: true

module Plurimath
  class Lean
    # Writes a Formula (or a Lean Statement node) as Lean 4 source. A
    # declaration's proof body becomes `by sorry` unless +proof: :preserve+
    # is given; a def/abbrev body written by the parser is kept. Formulas
    # from other notations are mapped through the common symbol table; a node
    # with no faithful Lean spelling raises UnsupportedError.
    class Writer
      KIND_NAMES = Plurimath.shareable({
        theorem: "theorem", lemma: "lemma", def: "def",
        abbrev: "abbrev", example: "example"
      }.freeze)
      DEFINITION_KINDS = Plurimath.shareable(%i[def abbrev].freeze)
      PROOFS = Plurimath.shareable(%i[sorry preserve].freeze)

      TOKENS = Plurimath.shareable({
        "Equal" => "=", "Ne" => "≠", "Neq" => "≠",
        "Less" => "<", "Greater" => ">", "Leq" => "≤", "Geq" => "≥",
        "Plus" => "+", "Minus" => "-", "Cdot" => "*", "Times" => "*",
        "Slash" => "/", "Mod" => "%",
        "Land" => "∧", "Wedge" => "∧", "Lor" => "∨", "Vee" => "∨",
        "Lnot" => "¬", "Neg" => "¬",
        "Rightarrow" => "→", "To" => "→", "UpcaseRightarrow" => "→",
        "Longrightarrow" => "→",
        "Leftrightarrow" => "↔", "Harr" => "↔", "Iff" => "↔",
        "Longleftrightarrow" => "↔",
        "Aa" => "∀", "Forall" => "∀", "Exi" => "∃", "Ee" => "∃",
        "Exists" => "∃", "In" => "∈", "Mapsto" => "=>",
        "Longmapsto" => "=>", "Comma" => ",", "Mathcolon" => ":",
        "Semicolon" => ";", "Vdash" => "⊢", "Top" => "True", "Bot" => "False"
      }.freeze)
      TYPE_SYMBOLS = Plurimath.shareable({
        "Nn" => "Nat", "Zz" => "Int", "Qq" => "Rat",
        "Rr" => "Real", "Cc" => "Complex"
      }.freeze)
      GLYPHS = Plurimath.shareable({
        "ℕ" => "Nat", "ℤ" => "Int", "ℚ" => "Rat", "ℝ" => "Real",
        "ℂ" => "Complex", "×" => "*", "·" => "*", "⋅" => "*", "−" => "-",
        "⇒" => "→", "⇔" => "↔", "⊢" => "⊢", "∈" => "∈",
        "⊆" => "⊆", "⊂" => "⊂", "∪" => "∪", "∩" => "∩", "∅" => "∅"
      }.freeze)
      FUNCTIONS = Plurimath.shareable({
        "Sin" => "Real.sin", "Cos" => "Real.cos", "Tan" => "Real.tan",
        "Cot" => "Real.cot", "Sec" => "Real.sec", "Csc" => "Real.csc",
        "Sinh" => "Real.sinh", "Cosh" => "Real.cosh", "Tanh" => "Real.tanh",
        "Exp" => "Real.exp", "Log" => "Real.log", "Ln" => "Real.log",
        "Abs" => "abs", "Floor" => "floor", "Ceil" => "ceil",
        "Sqrt" => "Real.sqrt", "Arctan" => "Real.arctan",
        "Arcsin" => "Real.arcsin", "Arccos" => "Real.arccos"
      }.freeze)
      PARENS = Plurimath.shareable({
        "Lround" => "(", "Rround" => ")", "Lsquare" => "[", "Rsquare" => "]",
        "Lcurly" => "{", "Rcurly" => "}", "Langle" => "⟨", "Rangle" => "⟩",
        "Vert" => "|", "Norm" => "‖", "Lfloor" => "⌊", "Rfloor" => "⌋",
        "Lceil" => "⌈", "Rceil" => "⌉"
      }.freeze)
      OPERATORS = Plurimath.shareable(%w[= + - * / ^ < > ≤ ≥ ≠ ∈ ⊢ ∀ ∃ ¬ ∧ ∨ → ↔ , : ;].freeze)

      def serialize(node, kind: nil, name: nil, proof: :sorry,
                    include_imports: true)
        @proof = normalize_proof(proof)
        if statements?(node)
          serialize_statements(statements_of(node), include_imports: include_imports)
        elsif kind
          statement = Statement.new(kind, name, [], formula_of(node))
          serialize_statements([statement], include_imports: include_imports)
        else
          expression(node)
        end
      end

      def expression(node)
        return "" if node.nil?

        if node.is_a?(Math::Formula)
          formula_text(node)
        else
          node_text(node)
        end
      end

      private

      def normalize_proof(proof)
        proof = proof.to_sym
        raise ArgumentError, "unknown proof mode #{proof.inspect}" unless PROOFS.include?(proof)

        proof
      end

      def statements?(node)
        node.is_a?(Statement) ||
          (node.is_a?(Math::Formula) && node.value.any?(Statement))
      end

      def statements_of(node)
        return [node] if node.is_a?(Statement)

        node.value.grep(Statement)
      end

      def serialize_statements(statements, include_imports:)
        lines = []
        if include_imports
          imports = statements.flat_map(&:imports).uniq
          lines.concat(imports.map { |name| "import #{name}" })
        end
        body = statement_body_lines(statements)
        (lines.empty? ? body : [lines.join("\n"), *body]).join("\n")
      end

      def statement_body_lines(statements)
        body = []
        namespace = nil
        statements.each do |statement|
          if statement.namespace != namespace
            body << "end #{namespace}" if namespace
            body << "namespace #{statement.namespace}" if statement.namespace
            namespace = statement.namespace
          end
          body << statement_text(statement)
        end
        body << "end #{namespace}" if namespace
        body
      end

      def statement_text(statement)
        parts = [KIND_NAMES.fetch(statement.kind, statement.kind.to_s)]
        parts << statement.name if statement.name
        statement.binders.each { |binder| parts << binder_text(binder, file: true) }
        unless empty_node?(statement.statement)
          parts << ":" << expression(statement.statement)
        end
        body = statement_value(statement)
        parts << ":=" << body if body
        parts.join(" ")
      end

      def statement_value(statement)
        if DEFINITION_KINDS.include?(statement.kind)
          return expression(statement.definition) if statement.definition
          return statement.body if statement.body

          return "sorry"
        end
        return statement.body if @proof == :preserve && statement.body

        "by sorry"
      end

      def binder_text(binder, file: false)
        names = binder.names.join(" ")
        type = empty_node?(binder.type) ? nil : expression(binder.type)
        content = if names.empty?
                    type.to_s
                  elsif type
                    "#{names} : #{type}"
                  else
                    names
                  end
        case binder.bracket
        when :implicit then "{#{content}}"
        when :strict_implicit then "{{#{content}}}"
        when :instance then "[#{content}]"
        when :bare then file ? "(#{content})" : content
        else "(#{content})"
        end
      end

      def formula_text(formula)
        tokens = formula.value
        return "" if tokens.empty?

        text = tokens.map { |token| expression(token) }.join(" ")
        text.gsub(" ,", ",")
      end

      def node_text(node)
        case node
        when Statement then statement_text(node)
        when Quantifier then quantifier_text(node)
        when Application then application_text(node)
        when TypeName then TypeName::LEAN.fetch(node.name, node.name.to_s)
        when Math::Number then node.value.to_s
        when Math::Function::Text then string_literal(node.parameter_one.to_s)
        when Math::Function::Fenced then fenced_text(node)
        when Math::Function::Power then power_text(node)
        when Math::Function::Frac then fraction_text(node)
        when Math::Function::Root then root_text(node)
        when Math::Function::Max, Math::Function::Min then extremum_text(node)
        when Math::Function::FontStyle then font_style_text(node)
        when Math::Symbols::Symbol then symbol_text(node)
        else unary_text(node)
        end
      end

      def quantifier_text(node)
        quantifier = case node.kind
                     when :exists then "∃"
                     when :lambda then "fun"
                     else "∀"
                     end
        binders = node.binders.map { |binder| binder_text(binder) }.join(" ")
        separator = node.kind == :lambda ? " => " : ", "
        body = expression(node.body)
        [quantifier, binders].reject(&:empty?).join(" ") + separator + body
      end

      def application_text(node)
        head = wrap_head(node.head)
        arguments = node.arguments.map { |argument| wrap_argument(argument) }
        ([head] + arguments).join(" ")
      end

      def wrap_head(node)
        node.is_a?(Application) ? "(#{expression(node)})" : expression(node)
      end

      def wrap_argument(node)
        return expression(node) unless compound_argument?(node)

        "(#{expression(node)})"
      end

      def compound_argument?(node)
        node.is_a?(Quantifier) ||
          (node.is_a?(Math::Formula) && node.value.size > 1)
      end

      def fenced_text(node)
        open = PARENS.fetch(short_name(node.parameter_one), "(")
        close = PARENS.fetch(short_name(node.parameter_three), ")")
        content = Array(node.parameter_two).map { |item| expression(item) }
        inner = content.join(" ").gsub(" ,", ",")
        "#{open}#{inner}#{close}"
      end

      def short_name(node)
        return nil unless node

        node.class.name.split("::").last
      end

      def power_text(node)
        base = operand_text(node.parameter_one)
        exponent = operand_text(node.parameter_two)
        "#{base} ^ #{exponent}"
      end

      def fraction_text(node)
        "#{operand_text(node.parameter_one)} / #{operand_text(node.parameter_two)}"
      end

      def root_text(node)
        if node.parameter_one.is_a?(Math::Number) && node.parameter_one.value.to_s == "2"
          "Real.sqrt #{operand_text(node.parameter_two)}"
        else
          unary_unsupported(node)
        end
      end

      def extremum_text(node)
        name = node.is_a?(Math::Function::Max) ? "max" : "min"
        tokens = Array(node.parameter_one)
        tokens = tokens.value if tokens.is_a?(Math::Formula)
        tokens = tokens.parameter_two if tokens.is_a?(Math::Function::Fenced)
        arguments = split_arguments(tokens).map { |arg| wrap_argument(arg) }
        ([name] + arguments).join(" ")
      end

      def split_arguments(tokens)
        arguments = [[]]
        Array(tokens).each do |token|
          if token.is_a?(Math::Symbols::Comma)
            arguments << []
          else
            arguments.last << token
          end
        end
        arguments.map do |items|
          items.size == 1 ? items.first : Math::Formula.new(items)
        end
      end

      def font_style_text(node)
        inner = node.parameter_one
        if node.is_a?(Math::Function::FontStyle::DoubleStruck) &&
            inner.is_a?(Math::Symbols::Symbol)
          mapped = { "N" => "Nat", "Z" => "Int", "Q" => "Rat",
                     "R" => "Real", "C" => "Complex" }.fetch(
                       Utility.html_entity_to_unicode(inner.value.to_s), nil
                     )
          return mapped if mapped
        end
        expression(inner)
      end

      def operand_text(node)
        text = expression(node)
        compound_operand?(node) ? "(#{text})" : text
      end

      def compound_operand?(node)
        node.is_a?(Quantifier) ||
          (node.is_a?(Math::Formula) && node.value.size > 1)
      end

      def unary_text(node)
        name = FUNCTIONS.fetch(node.class.name.split("::").last) do
          unary_unsupported(node)
        end
        return name unless node.respond_to?(:parameter_one) && node.parameter_one

        text = operand_text(node.parameter_one)
        text.empty? ? name : "#{name} #{text}"
      end

      def symbol_text(node)
        name = node.class.name.split("::").last
        return TOKENS.fetch(name) if TOKENS.key?(name)
        return TYPE_SYMBOLS.fetch(name) if TYPE_SYMBOLS.key?(name)
        return PARENS.fetch(name) if PARENS.key?(name)

        glyph = glyph_text(node)
        return GLYPHS.fetch(glyph) if GLYPHS.key?(glyph)
        return glyph if lean_identifier?(glyph)
        return glyph if OPERATORS.include?(glyph)

        unsupported(node, "no Lean spelling for symbol #{glyph.inspect}")
      end

      def glyph_text(node)
        if node.instance_of?(Math::Symbols::Symbol)
          return Utility.html_entity_to_unicode(node.value.to_s)
        end

        Utility.html_entity_to_unicode(node.to_unicodemath(options: {}).to_s)
      rescue StandardError
        Utility.html_entity_to_unicode(node.value.to_s)
      end

      def lean_identifier?(text)
        text.match?(/\A[\p{L}_][\p{L}\p{N}_']*(?:\.[\p{L}_][\p{L}\p{N}_']*)*\z/)
      end

      def string_literal(text)
        escaped = text.gsub("\\", "\\\\\\\\").gsub("\"", "\\\\\"")
        "\"#{escaped}\""
      end

      def empty_node?(node)
        node.nil? || (node.is_a?(Math::Formula) && node.value.empty?)
      end

      def formula_of(node)
        node.is_a?(Math::Formula) ? node : Math::Formula.new([node])
      end

      def unary_unsupported(node)
        unsupported(node, "no Lean spelling for #{node.class.name}")
      end

      def unsupported(node, detail)
        raise UnsupportedError.new(
          node.respond_to?(:value) ? node.value.to_s : node.class.name,
          detail,
        )
      end
    end
  end
end
