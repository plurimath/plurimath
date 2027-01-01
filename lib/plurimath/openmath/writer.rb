# frozen_string_literal: true

require "cgi"

module Plurimath
  class Openmath
    # Uses the shared precedence parser; unsupported semantics refuse explicitly.
    class Writer
      RELATIONS = {
        "=" => "eq", "<" => "lt", ">" => "gt", "≤" => "leq",
        "≥" => "geq", "≠" => "neq", "<=" => "leq", ">=" => "geq", "!=" => "neq",
        "∈" => "in"
      }.freeze
      RELATION_CLASSES = {
        "Equal" => "eq", "Ne" => "neq", "Neq" => "neq",
        "Less" => "lt", "Lt" => "lt", "Greater" => "gt", "Gt" => "gt",
        "Leq" => "leq", "Le" => "leq", "Geq" => "geq", "Ge" => "geq",
        "In" => "in"
      }.freeze

      CONNECTIVES = {
        "Land" => :and, "Wedge" => :and,
        "Lor" => :or, "Vee" => :or,
        "Veebar" => :xor, "Oplus" => :xor,
        "UpcaseRightarrow" => :implies, "Rightarrow" => :implies,
        "To" => :implies,
        "Leftrightarrow" => :iff, "Harr" => :iff, "Iff" => :iff
      }.freeze
      LOGIC_NAMES = {
        and: "and", or: "or", xor: "xor", implies: "implies",
        iff: "equivalent"
      }.freeze
      NEGATIONS = %w[Lnot Neg].freeze
      SETNAME1 = {
        nat: "N", int: "Z", rat: "Q", real: "R", complex: "C"
      }.freeze
      BINDERS = {
        forall: %w[quant1 forall], exists: %w[quant1 exists],
        lambda: %w[fns1 lambda]
      }.freeze
      DOCUMENT_STATEMENT_CLASSES = Plurimath.shareable(
        %w[Plurimath::Lean::Statement Plurimath::Metamath::Theorem].freeze,
      )

      def serialize(formula, version: 2)
        raise ArgumentError, "unsupported OpenMath version #{version.inspect}" unless [2, 3].include?(version)

        if formula.openmath_source_current?
          object = ::Openmath.parse(formula.openmath_source.to_xml, version: version)
          object.version = "#{version}.0"
          return validated_xml(object.to_xml(indent: 0), version)
        end

        if (annotation = semantics_annotation_xml(formula, version))
          return annotation
        end

        @version = version
        xml = %(<OMOBJ xmlns="http://www.openmath.org/OpenMath" version="#{version}.0">#{evaluate_node(formula)}</OMOBJ>)
        validated_xml(xml, version)
        ::Openmath.parse(xml, version: version).to_xml(indent: 0)
      end

      # A Formula whose single node is a MathML <semantics> carrying a
      # content-equivalent annotation (application/openmath+xml or
      # MathML-Content) writes that annotation as the OpenMath object; one
      # carrying no semantic annotation writes its presentation child.
      def semantics_annotation_xml(formula, version)
        return unless formula.is_a?(Math::Formula) && formula.value&.length == 1

        node = formula.value.first
        return unless node.is_a?(Math::Function::Semantics)

        if (xml = node.to_openmath(version: version))
          return validated_xml(
            ::Openmath.parse(xml, version: version).to_xml(indent: 0), version
          )
        end

        inner = node.parameter_one
        inner_formula = inner.is_a?(Math::Formula) ? inner : Math::Formula.new(Array(inner))
        return if inner_formula.value.empty?

        serialize(inner_formula, version: version)
      end

      def evaluate_node(node)
        case node
        when Math::Formula
          formula_xml(node)
        when Array
          Math::Evaluation::ExpressionParser.new(self, node).parse
        when Math::Number
          number(node)
        when Semantic
          node.value
        when Symbol
          base = node.cdbase ? %( cdbase="#{escape(node.cdbase)}") : ""
          %(<OMS cd="#{escape(node.cd)}" name="#{escape(node.value)}"#{base}/>)
        when Math::Symbols::Pi
          symbol_from_map("pi")
        when Math::Symbols::Symbol
          name = symbol_identifier(node)
          unsupported(node) unless name
          %(<OMV name="#{escape(name)}"/>)
        when Math::Function::Frac
          unsupported(node) if node.options&.key?(:choose)
          divide(evaluate_node(node.parameter_one), evaluate_node(node.parameter_two))
        when Math::Function::Power
          power(evaluate_node(node.parameter_one), evaluate_node(node.parameter_two))
        when Math::Function::Abs, Math::Function::Floor, Math::Function::Ceil
          cd, name = CdMap.class_key(node).split("/", 2)
          application(cd, name, evaluate_node(node.parameter_one))
        when Math::Function::Max, Math::Function::Min
          function_arguments(node)
        when Math::Function::Text
          unsupported(node) unless node.parameter_one.is_a?(String)
          "<OMSTR>#{escape(node.parameter_one)}</OMSTR>"
        when Math::Function::Fenced
          unless node.parameter_one.is_a?(Math::Symbols::Paren::Lround) &&
              node.parameter_three.is_a?(Math::Symbols::Paren::Rround)
            unsupported(node)
          end
          evaluate_node(node.parameter_two)
        when Plurimath::Lean::Statement then statement_xml(node)
        when Plurimath::Lean::Quantifier then quantifier_xml(node)
        when Plurimath::Lean::Application then application_xml(node)
        when Plurimath::Lean::TypeName then type_name_xml(node)
        when Plurimath::Metamath::Theorem then metatheorem_xml(node)
        when Math::Function::Semantics
          semantics_fragment(node)        else
          unsupported(node)
        end
      end

      def semantics_fragment(node)
        object = node.semantic_object(version: @version || 2)
        if object
          child = ::Openmath::Evaluation::Evaluator.ordered_children(object).first
          return ::Openmath::Canonical.xml(child) if child
        end

        evaluate_node(node.parameter_one)
      end

      def symbol_from_map(operation)
        cd, name = CdMap.writer_pair(operation) || %w[nums1 pi]
        %(<OMS cd="#{escape(cd)}" name="#{escape(name)}"/>)
      end

      def normalize_tokens(tokens)
        tokens
      end

      def relation_operator?(node)
        node.is_a?(Math::Symbols::Symbol) &&
          (RELATIONS.key?(glyph(node)) ||
            (@allow_relations && RELATION_CLASSES.key?(short_name(node))))
      end

      def logic_operator?(node)
        !connective(node).nil? || negation?(node)
      end

      def negation?(node)
        return false unless node.is_a?(Math::Symbols::Symbol)
        return true if NEGATIONS.include?(node.class.name.split("::").last)

        glyph(node) == "¬"
      end

      def connective(node)
        return nil unless node.is_a?(Math::Symbols::Symbol)

        name = node.class.name.split("::").last
        return CONNECTIVES[name] if CONNECTIVES.key?(name)

        case glyph(node)
        when "∧" then :and
        when "∨" then :or
        when "⊕" then :xor
        when "→", "⇒" then :implies
        when "↔", "⇔" then :iff
        end
      end

      def evaluate_operand(node)
        evaluate_node(node)
      end

      def relation(operator, left, right)
        unsupported("chained relations") if left.start_with?('<OMA><OMS cd="relation1"')
        name = relation_name(operator)
        cd = name == "in" ? "set1" : "relation1"
        application(cd, name, left, right)
      end

      def relation_name(operator)
        klass = short_name(operator)
        if @allow_relations && RELATION_CLASSES.key?(klass)
          return RELATION_CLASSES.fetch(klass)
        end

        RELATIONS.fetch(glyph(operator))
      end

      def logic(operator, left, right)
        application("logic1", LOGIC_NAMES.fetch(connective(operator)), left, right)
      end

      def logic_not(value)
        application("logic1", "not", value)
      end

      def add(left, right)
        apply_operation("plus", "arith1", "plus", left, right)
      end

      def subtract(left, right)
        apply_operation("minus", "arith1", "minus", left, right)
      end

      def multiply(left, right, **_options)
        # ExpressionParser supplies the spelling; OpenMath times is explicit.
        apply_operation("times", "arith1", "times", left, right)
      end

      def divide(left, right)
        apply_operation("divide", "arith1", "divide", left, right)
      end

      def power(left, right)
        apply_operation("power", "arith1", "power", left, right)
      end

      def negate(value)
        cd, name = CdMap.writer_pair("unary_minus") || %w[arith1 unary_minus]
        application(cd, name, value)
      end

      def positive(value)
        value
      end
      alias group positive

      def nary_function?(_node)
        false
      end

      def log_argument(node, _argument)
        unsupported(node)
      end

      def negated_mod(node)
        unsupported(node)
      end

      def unsupported(node)
        raise UnsupportedError.new(node.is_a?(String) ? node : node.class.name, :openmath)
      end

      private

      def validated_xml(xml, version)
        ::Openmath.validate!(xml, version: version)
        xml
      rescue ::Openmath::Validation::ValidationError => e
        raise UnsupportedError.new(e.message, :openmath)
      end

      def function_arguments(node)
        tokens = node.parameter_one
        tokens = tokens.value if tokens.is_a?(Math::Formula)
        tokens = tokens.parameter_two if tokens.is_a?(Math::Function::Fenced)
        arguments = [[]]
        Array(tokens).each do |token|
          if token.is_a?(Math::Symbols::Comma)
            arguments << []
          else
            arguments.last << token
          end
        end
        unsupported(node) if arguments.any?(&:empty?)
        operation = node.is_a?(Math::Function::Max) ? "max" : "min"
        cd, name = CdMap.writer_pair(operation) || %w[arith1 #{operation}]
        application(cd, name, *arguments.map { |argument| evaluate_node(argument) })
      end

      def apply_operation(operation, default_cd, default_name, left, right)
        cd, name = CdMap.writer_pair(operation) || [default_cd, default_name]
        application(cd, name, left, right)
      end

      def application(dictionary, name, *operands)
        %(<OMA><OMS cd="#{dictionary}" name="#{name}"/>#{operands.join}</OMA>)
      end

      def escape(value)
        CGI.escapeHTML(value.to_s)
      end

      def glyph(node)
        Utility.html_entity_to_unicode(node.value.to_s)
      end

      # A Formula holding Lean declarations or Metamath theorems is a
      # document, not one expression: OpenMath writes one statement at a time.
      def document_statement?(formula)
        formula.value.any? do |value|
          DOCUMENT_STATEMENT_CLASSES.include?(value.class.name)
        end
      end

      def formula_xml(formula)
        if document_statement?(formula)
          unsupported(formula) unless formula.value.size == 1
          return evaluate_node(formula.value.first)
        end

        Math::Evaluation::ExpressionParser.new(self, formula.value).parse
      end

      # A generic Symbol is an OpenMath variable when its text is a letter
      # identifier; a catalog letter class (the Greek variables) is one when
      # its Unicode glyph is a single letter.
      def symbol_identifier(node)
        return nil if node.operator?

        if node.instance_of?(Math::Symbols::Symbol)
          name = Utility.html_entity_to_unicode(node.value.to_s)
          return name if name.match?(/\A\p{L}[\p{L}\p{N}_]*\z/)

          return nil
        end

        glyph = Utility.html_entity_to_unicode(
          node.to_unicodemath(options: {}).to_s,
        )
        glyph if glyph.match?(/\A\p{L}\z/)
      rescue StandardError
        nil
      end

      def number(node)
        unsupported(node) unless node.base.nil? || node.base == 10

        value = node.value.to_s
        return "<OMI>#{escape(value)}</OMI>" if value.match?(/\A[+-]?\d+\z/)
        return %(<OMF dec="#{escape(value)}"/>) if value.match?(/\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/)

        unsupported(node)
      end

      def short_name(node)
        node.class.name.split("::").last
      end

      def with_relations
        previous = @allow_relations
        @allow_relations = true
        yield
      ensure
        @allow_relations = previous
      end

      def statement_xml(statement)
        with_relations do
          body_xml = statement_body_xml(statement)
          bind_xml(:forall, statement.binders, body_xml)
        end
      end

      def statement_body_xml(statement)
        if %i[def abbrev].include?(statement.kind) && statement.definition &&
            statement.name
          return definition_equality_xml(statement)
        end

        body = statement.statement || statement.definition
        unsupported(statement) if body.nil?
        evaluate_node(body)
      end

      def definition_equality_xml(statement)
        head = %(<OMV name="#{escape(statement.name)}"/>)
        arguments = statement.binders.flat_map(&:names).map do |name|
          %(<OMV name="#{escape(name)}"/>)
        end
        lhs = arguments.empty? ? head : "<OMA>#{head}#{arguments.join}</OMA>"
        application("relation1", "eq", lhs, evaluate_node(statement.definition))
      end

      def quantifier_xml(quantifier)
        with_relations do
          bind_xml(quantifier.kind, quantifier.binders,
                   evaluate_node(quantifier.body))
        end
      end

      def bind_xml(kind, binders, body_xml)
        variables = []
        hypotheses = []
        binders.each do |binder|
          type_xml = binder_type_xml(binder.type)
          if binder.names.empty?
            hypotheses << type_xml if type_xml
          else
            binder.names.each do |name|
              variables << binder_variable_xml(name, type_xml)
            end
          end
        end
        body_xml = wrap_hypotheses(kind, hypotheses, body_xml)
        return body_xml if variables.empty?

        cd, name = BINDERS.fetch(kind)
        %(<OMBIND><OMS cd="#{cd}" name="#{name}"/>) +
          %(<OMBVAR>#{variables.join}</OMBVAR>#{body_xml}</OMBIND>)
      end

      def wrap_hypotheses(kind, hypotheses, body_xml)
        return body_xml if hypotheses.empty? || kind == :lambda

        cd, name = kind == :exists ? %w[logic1 and] : %w[logic1 implies]
        hypotheses.reverse.reduce(body_xml) do |acc, hypothesis|
          application(cd, name, hypothesis, acc)
        end
      end

      def binder_type_xml(type)
        return nil if type.nil?
        return type_name_xml(type) if type.is_a?(Plurimath::Lean::TypeName)

        if type.is_a?(Math::Formula)
          return nil if type.value.empty?
          return evaluate_node(type.value.first) if type.value.size == 1
        end

        evaluate_node(type)
      end

      def binder_variable_xml(name, type_xml)
        variable = %(<OMV name="#{escape(name)}"/>)
        return variable unless type_xml

        %(<OMATTR><OMATP><OMS cd="sts" name="type"/>#{type_xml}) +
          %(</OMATP>#{variable}</OMATTR>)
      end

      def application_xml(node)
        with_relations do
          head = evaluate_node(node.head)
          arguments = node.arguments.map { |argument| evaluate_node(argument) }
          "<OMA>#{head}#{arguments.join}</OMA>"
        end
      end

      def type_name_xml(node)
        name = node.name.to_sym
        if SETNAME1.key?(name)
          return %(<OMS cd="setname1" name="#{SETNAME1.fetch(name)}"/>)
        end

        label = Plurimath::Lean::TypeName::LEAN.fetch(name, name.to_s)
        %(<OMV name="#{escape(label)}"/>)
      end

      def metatheorem_xml(node)
        with_relations do
          body = evaluate_node(node.statement)
          node.essential_hypotheses.reverse_each do |hypothesis|
            body = application("logic1", "implies",
                               evaluate_node(hypothesis.formula), body)
          end
          body
        end
      end
    end
  end
end
