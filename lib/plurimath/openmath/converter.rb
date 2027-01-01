# frozen_string_literal: true

module Plurimath
  class Openmath
    # The OpenMath object tree → Formula conversion for the bound core: the
    # content-dictionary symbols the evaluator also binds (nums1, arith1,
    # relation1, logic1). Literals, variables and applications convert to
    # the Formula node sequence the other notations produce; a symbol
    # outside the table refuses — nothing loses meaning silently.
    class Converter
      # application symbol → [plurimath infix symbol class, function class]
      APPLICATIONS = {
        "arith1/plus" => Math::Symbols::Plus,
        "arith1/times" => Math::Symbols::Cdot,
        "arith1/minus" => Math::Symbols::Minus,
        "arith1/unary_minus" => Math::Symbols::Minus,
        "arith1/divide" => Math::Symbols::Slash,
        "arith1/power" => nil, # Function::Power, handled structurally
        "arith1/abs" => nil, # Function::Abs
        "minmax1/max" => Math::Function::Max,
        "minmax1/min" => Math::Function::Min,
        "relation1/eq" => Math::Symbols::Equal,
        "relation1/neq" => Math::Symbols::Ne,
        "relation1/gt" => Math::Symbols::Greater,
        "relation1/lt" => Math::Symbols::Less,
        "relation1/geq" => Math::Symbols::Geq,
        "relation1/leq" => Math::Symbols::Leq,
        "logic1/and" => Math::Symbols::Land,
        "logic1/or" => Math::Symbols::Lor,
        "logic1/xor" => Math::Symbols::Veebar,
        "logic1/implies" => Math::Symbols::UpcaseRightarrow,
        "logic1/equivalent" => Math::Symbols::Leftrightarrow,
        "set1/in" => Math::Symbols::In,
      }.freeze

      # Binder heads the converter reads: quant1/forall and quant1/exists
      # over an OMBVAR with optionally typed variables. Other binders,
      # including fns1/lambda, keep their retained Semantic XML.
      BINDERS = {
        "quant1/forall" => :forall,
        "quant1/exists" => :exists,
      }.freeze
      SETNAME_TYPES = {
        "N" => :nat, "Z" => :int, "Q" => :rat,
        "R" => :real, "C" => :complex
      }.freeze

      # logic1 constants: the truth values the Evaluator reads from top/bot.
      LOGIC_CONSTANTS = {
        "true" => Math::Symbols::Top,
        "false" => Math::Symbols::Bot,
      }.freeze

      # arith1/sum and arith1/product fold a lambda over an integer interval.
      ITERATIONS = {
        "arith1/sum" => Math::Function::Sum,
        "arith1/product" => Math::Function::Prod,
      }.freeze

      INTEGER_OPERATIONS = %w[arith1/root integer1/quotient integer1/remainder].freeze

      UNARY_FUNCTIONS = {
        "arith1/abs" => Math::Function::Abs,
        "rounding1/floor" => Math::Function::Floor,
        "rounding1/ceiling" => Math::Function::Ceil,
        "linalg1/determinant" => Math::Function::Det,
        "transc1/exp" => Math::Function::Exp,
        "transc1/ln" => Math::Function::Ln,
        "transc1/sin" => Math::Function::Sin,
        "transc1/cos" => Math::Function::Cos,
        "transc1/tan" => Math::Function::Tan,
        "transc1/sec" => Math::Function::Sec,
        "transc1/csc" => Math::Function::Csc,
        "transc1/cot" => Math::Function::Cot,
        "transc1/sinh" => Math::Function::Sinh,
        "transc1/cosh" => Math::Function::Cosh,
        "transc1/tanh" => Math::Function::Tanh,
        "transc1/sech" => Math::Function::Sech,
        "transc1/csch" => Math::Function::Csch,
        "transc1/coth" => Math::Function::Coth,
        "transc1/arcsin" => Math::Function::Arcsin,
        "transc1/arccos" => Math::Function::Arccos,
        "transc1/arctan" => Math::Function::Arctan,
      }.freeze

      attr_reader :object

      def initialize(object)
        @object = object
      end

      def to_formula
        formula = convert(object)
        formula = Math::Formula.new([formula]) unless formula.is_a?(Math::Formula)
        formula
      end

      def convert(node)
        if node.respond_to?(:cdbase) && node.cdbase &&
            node.cdbase.delete_suffix("/") != "http://www.openmath.org/cd" &&
            !node.is_a?(::Openmath::V2::Oms) && !node.is_a?(::Openmath::V3::Oms)
          raise UnsupportedError.new("inherited cdbase", :openmath)
        end

        case node
        when ::Openmath::V2::Omobj, ::Openmath::V3::Omobj
          children = ::Openmath::Evaluation::Evaluator.ordered_children(node)
          raise UnsupportedError.new(@object.to_s, :openmath) unless children.size == 1

          convert(children.first)
        when ::Openmath::V2::Omi, ::Openmath::V3::Omi
          value = node.value.join.strip.delete(" ")
          raise UnsupportedError.new(value, :openmath) unless value.match?(/\A[+-]?\d+\z/)

          Math::Number.new(value)
        when ::Openmath::V2::Omf, ::Openmath::V3::Omf
          value = float_literal(node)
          raise UnsupportedError.new(node.to_xml(indent: 0), :openmath) unless value.finite?

          Math::Number.new(value.to_s)
        when ::Openmath::V2::Oms, ::Openmath::V3::Oms
          standard = node.cdbase.nil? || node.cdbase.delete_suffix("/") == "http://www.openmath.org/cd"
          if node.cd == "nums1" && node.name == "pi" && standard
            Math::Symbols::Pi.new
          elsif node.cd == "logic1" && LOGIC_CONSTANTS.key?(node.name) && standard
            LOGIC_CONSTANTS.fetch(node.name).new
          elsif node.cd == "setname1" && SETNAME_TYPES.key?(node.name) && standard
            Plurimath::Lean::TypeName.new(SETNAME_TYPES.fetch(node.name))
          else
            Symbol.new(node.name, cd: node.cd, cdbase: node.cdbase)
          end
        when ::Openmath::V2::Omv, ::Openmath::V3::Omv
          Math::Symbols::Symbol.new(node.name)
        when ::Openmath::V2::Omstr, ::Openmath::V3::Omstr
          Math::Function::Text.new(node.value.join)
        when ::Openmath::V2::Oma, ::Openmath::V3::Oma
          application(node)
        when ::Openmath::V2::Ombind, ::Openmath::V3::Ombind
          binding(node)
        when ::Openmath::V2::Ome, ::Openmath::V3::Ome
          Semantic.new(node.to_xml(indent: 0))
        else
          raise UnsupportedError.new(node.class.name, :openmath)
        end
      end

      private

      def float_literal(node)
        ::Openmath::Evaluation::Evaluator.float_literal(node)
      rescue ArgumentError
        raise UnsupportedError.new(node.to_xml(indent: 0), :openmath)
      end

      def integer_operation(key, operands)
        case key
        when "arith1/root"
          # arith1/root(x, n): the n-th root of x; Root takes (index, radicand).
          Math::Function::Root.new(operands.last, operands.first)
        when "integer1/quotient"
          Math::Function::Floor.new(Math::Function::Frac.new(*operands))
        else
          Math::Function::Mod.new(*operands)
        end
      end

      def application(node)
        children = ::Openmath::Evaluation::Evaluator.ordered_children(node)
        operator = children.first
        unless operator.is_a?(::Openmath::V2::Oms) || operator.is_a?(::Openmath::V3::Oms)
          return variable_application(children)
        end

        key = CdMap.canonical_key(operator.cd, operator.name) ||
          "#{operator.cd}/#{operator.name}"
        check_binding(operator, key)
        # The pmquant quantity constructors evaluate from the retained
        # OpenMath source (Formula#evaluate); the node keeps the application
        # and refuses every presentation, like any unbound CD symbol.
        return Semantic.new(node.to_xml(indent: 0)) if operator.cd == "pmquant"

        return based_integer(node, children.drop(1)) if key == "nums1/based_integer"
        return iteration(key, children.drop(1)) if ITERATIONS.key?(key)

        operands = children.drop(1).map { |child| operand(child) }
        raise UnsupportedError.new(key, :openmath) unless arity(key) === operands.size

        case key
        when "arith1/unary_minus"
          Math::Formula.new([Math::Symbols::Minus.new, operands.first])
        when "logic1/not"
          Math::Formula.new([Math::Symbols::Lnot.new, operands.first])
        when "arith1/power"
          Math::Function::Power.new(*operands)
        when "nums1/integer"
          unless operands.first.is_a?(Math::Number) && operands.first.value.match?(/\A[+-]?\d+\z/)
            raise UnsupportedError.new(key, :openmath)
          end

          operands.first
        when "nums1/rational"
          Math::Function::Frac.new(*operands)
        when *INTEGER_OPERATIONS
          integer_operation(key, operands)
        when *UNARY_FUNCTIONS.keys
          UNARY_FUNCTIONS.fetch(key).new(operands.first)
        when "minmax1/max", "minmax1/min"
          arguments = operands.flat_map.with_index do |item, index|
            index.zero? ? [item] : [Math::Symbols::Comma.new, item]
          end
          fenced = Math::Function::Fenced.new(
            Math::Symbols::Paren::Lround.new, arguments, Math::Symbols::Paren::Rround.new
          )
          APPLICATIONS.fetch(key).new(fenced)
        else
          infix = APPLICATIONS[key]
          raise UnsupportedError.new(key, :openmath) unless infix

          Math::Formula.new(operands.flat_map.with_index do |item, index|
            index.zero? ? [item] : [infix.new, item]
          end)
        end
      end

      # nums1/based_integer(base, digits): the integer the digit string
      # spells in the base (2..36), converted to its decimal literal.
      def based_integer(node, arguments)
        raise UnsupportedError.new("nums1/based_integer", :openmath) unless arguments.size == 2

        base, digits = arguments
        unless base.is_a?(::Openmath::V2::Omi) || base.is_a?(::Openmath::V3::Omi)
          raise UnsupportedError.new(node.to_s, :openmath)
        end
        unless digits.is_a?(::Openmath::V2::Omstr) || digits.is_a?(::Openmath::V3::Omstr)
          raise UnsupportedError.new(node.to_s, :openmath)
        end

        radix = convert(base).value.to_i
        text = digits.value.join.strip
        unless radix.between?(2, 36) && text.match?(/\A[+-]?[0-9a-z]+\z/i)
          raise UnsupportedError.new(node.to_s, :openmath)
        end

        Math::Number.new(Integer(text, radix).to_s)
      rescue ArgumentError
        raise UnsupportedError.new(node.to_s, :openmath)
      end

      # arith1/sum(interval1/interval(a, b), lambda(i, body)): the bounded
      # Sum/Prod the numeric evaluator iterates. Other domains refuse.
      def iteration(key, arguments)
        raise UnsupportedError.new(key, :openmath) unless arguments.size == 2

        domain, closure = arguments
        unless domain.is_a?(::Openmath::V2::Oma) || domain.is_a?(::Openmath::V3::Oma)
          raise UnsupportedError.new(key, :openmath)
        end

        head, low, high, *extra = ::Openmath::Evaluation::Evaluator.ordered_children(domain)
        unless head.respond_to?(:cd) && head.cd == "interval1" && head.name == "interval" &&
            high && extra.empty?
          raise UnsupportedError.new(key, :openmath)
        end

        check_binding(head, "interval1/interval")
        name, body = lambda_parts(closure, key)
        lower = Math::Formula.new([Math::Symbols::Symbol.new(name), Math::Symbols::Equal.new, convert(low)])
        ITERATIONS.fetch(key).new(lower, convert(high), convert(body))
      end

      def lambda_parts(node, key)
        unless node.is_a?(::Openmath::V2::Ombind) || node.is_a?(::Openmath::V3::Ombind)
          raise UnsupportedError.new(key, :openmath)
        end

        binder = node.oms_value.first
        variables = node.ombvar_value.first
        body = ::Openmath::Evaluation::Evaluator.ordered_children(node).drop(2)
        names = variables ? ::Openmath::Evaluation::Evaluator.ordered_children(variables) : []
        unless binder&.cd == "fns1" && binder.name == "lambda" && body.size == 1 &&
            names.size == 1 && (names.first.is_a?(::Openmath::V2::Omv) || names.first.is_a?(::Openmath::V3::Omv))
          raise UnsupportedError.new(key, :openmath)
        end

        [names.first.name, body.first]
      end

      def arity(key)
        case key
        when "arith1/unary_minus", "nums1/integer", "logic1/not", *UNARY_FUNCTIONS.keys then 1
        when "logic1/and", "logic1/or", "logic1/xor" then 2..Float::INFINITY
        when "arith1/plus", "arith1/times", "minmax1/max", "minmax1/min" then 1..Float::INFINITY
        else 2
        end
      end

      def check_binding(operator, key)
        bound = CdMap.binding_key(operator.cd, operator.name) ||
          UNARY_FUNCTIONS.key?(key) ||
          key == "logic1/equivalent"
        raise UnsupportedError.new(key, :openmath) unless bound
        base = operator.cdbase&.delete_suffix("/")
        return if base.nil? || base == "http://www.openmath.org/cd"
        return if operator.cd == "pmquant" && base == "http://www.plurimath.org/cd"

        raise UnsupportedError.new(key, :openmath)
      end

      def binding(node)
        children = ::Openmath::Evaluation::Evaluator.ordered_children(node)
        kind = binding_kind(children.first)
        return Semantic.new(node.to_xml(indent: 0)) unless kind

        ombvar = children[1]
        body_nodes = children.drop(2)
        unless ombvar && body_nodes.size == 1
          raise UnsupportedError.new(node.to_xml(indent: 0), :openmath)
        end

        binders = ::Openmath::Evaluation::Evaluator.ordered_children(ombvar).map do |var|
          binder_from(var)
        end
        body = formula_node(convert(body_nodes.first))
        Plurimath::Lean::Quantifier.new(kind, binders, body)
      end

      def binding_kind(head)
        return nil unless head.is_a?(::Openmath::V2::Oms) || head.is_a?(::Openmath::V3::Oms)

        BINDERS["#{head.cd}/#{head.name}"]
      end

      def binder_from(var)
        case var
        when ::Openmath::V2::Omv, ::Openmath::V3::Omv
          Plurimath::Lean::Binder.new(:bare, [var.name], nil)
        when ::Openmath::V2::Omattr, ::Openmath::V3::Omattr
          attributed_binder(var)
        else
          raise UnsupportedError.new(var.class.name, :openmath)
        end
      end

      def attributed_binder(node)
        children = ::Openmath::Evaluation::Evaluator.ordered_children(node)
        variable = children.last
        unless variable.is_a?(::Openmath::V2::Omv) || variable.is_a?(::Openmath::V3::Omv)
          raise UnsupportedError.new(node.to_xml(indent: 0), :openmath)
        end

        pairs = ::Openmath::Evaluation::Evaluator.ordered_children(children.first)
        type = attribute_type(pairs)
        Plurimath::Lean::Binder.new(:bare, [variable.name], type)
      end

      def attribute_type(pairs)
        pairs.each_slice(2) do |key, value|
          next unless key.is_a?(::Openmath::V2::Oms) || key.is_a?(::Openmath::V3::Oms)
          next unless key.cd == "sts" && key.name == "type" && value

          return formula_node(convert(value))
        end
        nil
      end

      def variable_application(children)
        head = node_value(convert(children.first))
        arguments = children.drop(1).map { |child| node_value(convert(child)) }
        Plurimath::Lean::Application.new(head, arguments)
      end

      def node_value(value)
        return value unless value.is_a?(Math::Formula)

        value.value.size == 1 ? value.value.first : value
      end

      def formula_node(value)
        value.is_a?(Math::Formula) ? value : Math::Formula.new([value])
      end

      def operand(node)
        converted = convert(node)
        return converted unless converted.is_a?(Math::Formula) && converted.value.size > 1

        Math::Function::Fenced.new(Math::Symbols::Paren::Lround.new,
                                   converted.value, Math::Symbols::Paren::Rround.new)
      end
    end
  end
end
