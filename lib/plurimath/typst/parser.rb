# frozen_string_literal: true

module Plurimath
  class Typst
    # Recursive-descent parser for Typst math, following the precedence and
    # grouping of Typst's own parser (typst-syntax parser.rs): `/` (left
    # associative) for fractions, `_` and `^` (right associative, chainable)
    # for attachments, `'` for primes, function calls and prefixed roots.
    #
    # Input is one equation: `$...$` (inline) or `$ ... $` (block, when the
    # content starts and ends with whitespace), or bare math content. `#set`
    # and `#show` lines are ignored; any other code expression is refused.
    class Parser
      PREC_FRAC = 1
      PREC_ATTACH = 2
      PREC_FUNC = 2
      PREC_ROOT = 2

      # #set / #show statements, which set rules rather than math content.
      DIRECTIVE_LINE = /\A[ \t]*#(?:set|show)\b/
      STOP_TOP = %i[eof].freeze
      STOP_ARG = %i[comma semicolon rparen eof].freeze
      STOP_DELIMITED = %i[close_delim eof].freeze
      ATTACH_OPS = %i[hat underscore].freeze

      FUNCTIONS = Constants::FUNCTIONS
      ACCENTS = Constants::ACCENTS
      OPERATOR_NAMES = Constants::OPERATOR_NAMES
      SYMBOL_NAME = SymbolTable::SYMBOLS

      attr_reader :display

      def initialize(text)
        @source = text.to_s
        prepare
        @tokens = Lexer.new(@content, source: @source,
                                      base_char: @content_start).tokenize
        @index = 0
      end

      # Returns the Formula built by Mapper from the parsed syntax tree.
      def parse
        if current.type == :eof
          error("Typst input has no formula", current.start, "empty")
        end

        tree = parse_sequence(STOP_TOP)
        unless current.type == :eof
          error("unexpected `#{current.text}`", current.start, "unexpected-token")
        end

        Mapper.new(source: @source).call(tree, display: display_mode)
      end

      private

      # Blanks #set/#show lines (keeping their characters so offsets stay
      # true), then finds the equation region and its delimiters.
      def prepare
        working = blank_directives(@source).chars
        first = working.index { |char| !char.match?(/\s/) }
        if first.nil?
          raise ParseError.new("Typst input has no formula",
                               source: @source, char_offset: 0,
                               category: "empty")
        end
        last = working.rindex { |char| !char.match?(/\s/) }

        if working[first] == "$"
          prepare_delimited(working, first, last)
        else
          check_no_dollar(working, first, last)
          @content_start = first
          @content = working[first..last].join
          @display = nil
        end
      end

      def blank_directives(source)
        source.lines.map do |line|
          next line unless line.match?(DIRECTIVE_LINE)

          line.gsub(/[^\n]/, " ")
        end.join
      end

      def prepare_delimited(working, first, last)
        closing = find_closing_dollar(working, first + 1, last)
        if closing.nil?
          error_at("unterminated equation: expected a closing `$`", first,
                   "unterminated-equation")
        end
        if closing != last
          error_at("only one Typst equation is supported", closing,
                   "multiple-equations")
        end

        body = working[(first + 1)...last]
        if body.none? { |char| !char.match?(/\s/) }
          error_at("Typst input has no formula", first, "empty")
        end

        block = body.first.match?(/\s/) && body.last.match?(/\s/)
        @content_start = first + 1
        @content = body.join
        @display = block ? :block : :inline
      end

      def find_closing_dollar(working, from, last)
        (from..last).find do |index|
          next false unless working[index] == "$"

          !escaped?(working, index)
        end
      end

      def escaped?(chars, index)
        backslashes = 0
        cursor = index - 1
        while cursor >= 0 && chars[cursor] == "\\"
          backslashes += 1
          cursor -= 1
        end
        backslashes.odd?
      end

      def check_no_dollar(working, first, last)
        (first..last).each do |index|
          next unless working[index] == "$"
          next if escaped?(working, index)

          error_at("unexpected `$` in math content", index,
                   "unexpected-delimiter")
        end
      end

      def display_mode
        return :display if @display.nil?

        @display == :block ? :display : :inline
      end

      # --- token helpers -------------------------------------------------

      def current
        @tokens[@index]
      end

      def peek(offset = 1)
        @tokens[@index + offset] || @tokens.last
      end

      def advance
        token = @tokens[@index]
        @index += 1 if @index < @tokens.length - 1
        token
      end

      def at?(type)
        current.type == type
      end

      def at_rparen?
        current.type == :close_delim && current.text == ")"
      end

      def stop_token?(token, stop_types)
        stop_types.include?(token.type) ||
          (stop_types.include?(:rparen) && token.type == :close_delim &&
            token.text == ")")
      end

      def error(message, char_offset, category)
        raise ParseError.new(message, source: @source,
                                      char_offset: char_offset,
                                      category: category)
      end

      def error_at(message, relative_offset, category)
        error(message, (@content_start || 0) + relative_offset, category)
      end

      # --- grammar -------------------------------------------------------

      def parse_sequence(stop_types)
        items = []
        until stop_token?(current, stop_types) || current.type == :eof
          before = @index
          items << parse_expr(0, stop_types: [])
          if @index == before
            error("unexpected `#{current.text}`", current.start,
                  "unexpected-token")
          end
        end
        Ast::Sequence.new(items)
      end

      def parse_expr(min_prec, stop_types:)
        node, continuable = parse_primary

        if continuable && min_prec <= PREC_FUNC &&
            at?(:open_delim) && !current.space_before
          node = Ast::Sequence.new([node, parse_delimited])
        end

        loop do
          break if stop_token?(current, stop_types)

          op = operator_for(current)
          break unless op

          wrapper, _assoc, prec = op
          break if prec < min_prec

          node = wrapper == :frac ? apply_fraction(prec, node) : apply_attach(prec, node)
        end
        node
      end

      # Infix and postfix operators with their precedence, as Typst's
      # math_op/2 reports them.
      def operator_for(token)
        case token.type
        when :slash then [:frac, :left, PREC_FRAC]
        when :underscore, :hat then [:attach, :right, PREC_ATTACH]
        when :primes then token.space_before ? nil : [:attach, nil, PREC_ATTACH]
        end
      end

      def apply_fraction(prec, node)
        advance # /
        left = unparen(node)
        right = unparen(parse_expr(prec + 1, stop_types: []))
        Ast::Frac.new(left, right)
      end

      def apply_attach(prec, node)
        op_token = advance
        top = nil
        bottom = nil
        primes = 0

        if op_token.type == :primes
          primes = op_token.value
          chain_ops = ATTACH_OPS.dup
        else
          chain_ops = ATTACH_OPS - [op_token.type]
          rhs = unparen(parse_expr(prec, stop_types: chain_ops))
          op_token.type == :hat ? top = rhs : bottom = rhs
        end

        while chain_ops.include?(current.type)
          op = advance
          chain_ops -= [op.type]
          rhs = unparen(parse_expr(prec, stop_types: chain_ops))
          op.type == :hat ? top = rhs : bottom = rhs
        end

        Ast::Attach.new(node, top, bottom, primes)
      end

      def unparen(node)
        if node.is_a?(Ast::Delimited) && node.open == "(" && node.close == ")"
          node.body
        else
          node
        end
      end

      # Returns [node, continuable?]; a continuable primary directly followed
      # by `(` groups with the delimiters as an implicit function call.
      def parse_primary
        token = current
        case token.type
        when :letter then take(Ast::Letter.new(token.value), true)
        when :ident then parse_ident
        when :number then take(Ast::Number.new(token.value), false)
        when :string then take(Ast::Str.new(token.value), true)
        when :symbol then take(Ast::Symbol.new(token.value), false)
        when :shorthand then take(Ast::Shorthand.new(token.text, token.value), false)
        when :escape then take(Ast::Symbol.new(token.value), true)
        when :primes then take(Ast::Primes.new(token.value), true)
        when :linebreak then take(Ast::Linebreak.new(nil), false)
        when :align then take(Ast::Align.new(nil), false)
        when :comma, :semicolon, :close_delim
          take(Ast::Symbol.new(token.text), false)
        when :root then parse_root
        when :open_delim then [parse_delimited, false]
        when :code
          error("unsupported code expression `#{token.text}`", token.start,
                "unsupported-code")
        else
          error(expression_error_message(token), token.start, "unexpected-token")
        end
      end

      def take(node, continuable)
        advance
        [node, continuable]
      end

      def expression_error_message(token)
        if token.type == :eof
          "unexpected end of input: expected expression"
        else
          "expected expression, found `#{token.text}`"
        end
      end

      def parse_ident
        token = advance
        name = token.text
        if at?(:open_delim) && current.text == "(" && !current.space_before
          if callable_function?(name)
            args = parse_call_args
            return [Ast::Call.new(canonical_name(name), args, token.start), false]
          end
          unless callable_symbol?(name) || operator_name?(name)
            error("unknown variable: `#{name}`", token.start, "unknown-identifier")
          end
        end
        [Ast::Ident.new(canonical_name(name), token.start), true]
      end

      def callable_function?(raw)
        name = canonical_name(raw)
        FUNCTIONS.key?(name) || ACCENTS.key?(name)
      end

      def callable_symbol?(raw)
        return true if operator_name?(raw)

        SYMBOL_NAME.key?(canonical_name(raw))
      end

      def operator_name?(raw)
        OPERATOR_NAMES.key?(canonical_name(raw))
      end

      # Names may be written through their modules: sym.arrow.r,
      # math.frac, std.math.sin.
      def canonical_name(raw)
        name = raw.delete_prefix("std.math.")
        name = name.delete_prefix("math.")
        name.delete_prefix("sym.")
      end

      def parse_root
        token = advance
        radicand = parse_expr(PREC_ROOT, stop_types: [])
        [Ast::Root.new(token.text, unparen(radicand)), false]
      end

      def parse_delimited
        open = advance
        body = parse_sequence(STOP_DELIMITED)
        if at?(:close_delim)
          close = advance
          Ast::Delimited.new(open.text, body, close.text)
        else
          Ast::Sequence.new([Ast::Symbol.new(open.text)] + body.items)
        end
      end

      def parse_call_args
        advance # (
        positional = []
        named = {}
        group = []

        loop do
          break if at_rparen?

          if at?(:eof)
            error("unclosed function arguments: expected `)`", current.start,
                  "unclosed-delimiter")
          end

          if at?(:comma)
            group << Ast::Sequence.new([])
            advance
            next
          elsif at?(:semicolon)
            positional << Ast::Row.new(group) unless group.empty?
            group = []
            advance
            next
          end

          named_arg = named_arg_info
          if named_arg
            name, count = named_arg
            @index += count
            value = parse_arg_value
            raise_empty_named_arg(name) if empty_arg?(value)
            named[name] = value
          else
            group << parse_arg_value
          end

          if at?(:comma)
            advance
          elsif at?(:semicolon)
            positional << Ast::Row.new(group) unless group.empty?
            group = []
            advance
          end
        end

        unless group.empty?
          if positional.empty?
            positional.concat(group)
          else
            positional << Ast::Row.new(group)
          end
        end

        advance # )
        Ast::Args.new(positional, named)
      end

      def parse_arg_value
        if at?(:code)
          token = advance
          return Ast::Code.new(token.value, token.start)
        end

        parse_sequence(STOP_ARG)
      end

      def empty_arg?(value)
        value.is_a?(Ast::Sequence) && value.items.empty?
      end

      def raise_empty_named_arg(name)
        error("expected expression for named argument `#{name}`", current.start,
              "unexpected-token")
      end

      # A named argument is a contiguous identifier (optionally hyphenated
      # for names like row-gap) directly followed by `:`.
      def named_arg_info
        return nil unless %i[ident letter].include?(current.type)
        return nil if current.type == :ident && current.text.include?(".")

        cursor = @index
        parts = +""
        loop do
          token = @tokens[cursor]
          return nil unless token
          return nil if cursor > @index && token.space_before

          case token.type
          when :ident
            return nil unless token.text.match?(/\A[\p{L}_][\p{L}\p{N}_-]*\z/)

            parts << token.text
          when :letter, :number
            parts << token.text
          when :shorthand
            return nil unless token.text == "-"

            parts << "-"
          when :symbol
            return [parts, cursor - @index + 1] if token.text == ":"

            return nil
          else
            return nil
          end
          cursor += 1
        end
      end
    end
  end
end
