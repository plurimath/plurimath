# frozen_string_literal: true

module Plurimath
  class Typst
    # Maps the Typst syntax tree (Ast) to the shared Plurimath::Math::Formula
    # model. Symbols resolve through the MathML symbol tables, so a Typst
    # `alpha` is the same Alpha node a LaTeX `\alpha` or MathML `α` builds.
    class Mapper
      Constants = Typst::Constants
      SymbolName = SymbolTable::SYMBOLS

      # Accent kinds with a dedicated Formula class; the rest become an
      # Overset of the accent symbol.
      ACCENT_CLASSES = Plurimath.shareable({
        "Hat" => :Hat,
        "Tilde" => :Tilde,
        "Bar" => :Bar,
        "Dot" => :Dot,
        "Ddot" => :Ddot,
        "Vec" => :Vec,
        "Overleftrightarrow" => :Overleftrightarrow,
      }.freeze)
      ACCENT_ENTITIES = Plurimath.shareable({
        "Grave" => "&#x60;",
        "Acute" => "&#xb4;",
        "AcuteDouble" => "&#x2dd;",
        "Breve" => "&#x2d8;",
        "Caron" => "&#x2c7;",
        "Circle" => "&#x2218;",
        "DotTriple" => "&#x20db;",
        "DotQuad" => "&#x20dc;",
        "ArrowL" => "&#x2190;",
        "Harpoon" => "&#x21c0;",
        "HarpoonLt" => "&#x21bc;",
      }.freeze)

      # Accent characters (including combining marks) that accent(base,
      # accent) recognizes.
      COMBINING_ACCENTS = Plurimath.shareable({
        "\u0300" => "Grave",
        "\u0301" => "Acute",
        "\u0302" => "Hat",
        "\u0303" => "Tilde",
        "\u0304" => "Bar",
        "\u0305" => "Bar",
        "\u0306" => "Breve",
        "\u0307" => "Dot",
        "\u0308" => "Ddot",
        "\u030c" => "Caron",
        "\u20db" => "DotTriple",
        "\u20dc" => "DotQuad",
      }.freeze)

      # The Typst font style functions and their Formula FontStyle subclasses.
      FONT_FUNCTIONS = Plurimath.shareable({
        "upright" => :Normal,
        "serif" => :Normal,
        "italic" => :Italic,
        "bold" => :Bold,
        "sans" => :SansSerif,
        "frak" => :Fraktur,
        "mono" => :Monospace,
        "bb" => :DoubleStruck,
        "cal" => :Script,
        "scr" => :Script,
      }.freeze)

      # Unsupported over/under delimiters.
      UNSUPPORTED_BRACKETS = Plurimath.shareable(
        %w[underbracket overbracket underparen overparen undershell overshell].freeze,
      )

      # attach corner arguments the Formula model has no node for.
      CORNER_ATTACHMENTS = Plurimath.shareable(%w[tl bl tr br].freeze)

      # Unary operators whose operator node binds the following expression.
      OPERATOR_CLASSES = Plurimath.shareable(
        Constants::OPERATORS.values.compact.to_h { |name| [name, true] }.freeze,
      )

      def initialize(source: nil)
        @source = source
      end

      def call(tree, display: :display)
        nodes = map_sequence(tree.items)
        Math::Formula.new(nodes, display_style: display == :display)
      end

      private

      def map_sequence(items)
        nodes = []
        index = 0
        while index < items.length
          node = map_item(items[index])
          index += 1
          if nary_consumer?(node) && bindable?(items[index])
            operand = map_item(items[index])
            index += 1
            assign_operand(node, operand)
          elsif operator_consumer?(node) && bindable?(items[index])
            node.parameter_one = map_item(items[index])
            index += 1
          end
          nodes << node unless node.nil?
        end
        nodes
      end

      def bindable?(item)
        return false if item.nil?
        return false if item.is_a?(Ast::Align) || item.is_a?(Ast::Linebreak)
        return false if item.is_a?(Ast::Symbol) &&
          (Constants::CLOSE_DELIMITERS.key?(item.value) ||
            Constants::OPEN_DELIMITERS.key?(item.value))

        true
      end

      def map_item(node)
        case node
        when Ast::Sequence then collapse(map_sequence(node.items))
        when Ast::Letter then letter_node(node.value)
        when Ast::Ident then ident_node(node.name, node.position)
        when Ast::Number then Math::Number.new(node.value)
        when Ast::Str then Math::Function::Text.new(node.value)
        when Ast::Symbol, Ast::Shorthand then symbol_for_char(node.value)
        when Ast::Primes then prime_node(node.amount)
        when Ast::Delimited then fenced_node(node)
        when Ast::Frac then frac_node(node)
        when Ast::Attach then attach_node(node)
        when Ast::Root then root_node(node)
        when Ast::Call then call_node(node)
        when Ast::Linebreak then Math::Function::Linebreak.new
        when Ast::Align then nil
        when Ast::Code
          error("unsupported code expression `#{node.text}`", node.position,
                "unsupported-code")
        else
          error("unsupported Typst construct #{node.class}", 0, "unsupported-construct")
        end
      end

      def collapse(nodes)
        nodes = Array(nodes).flatten.compact
        return nil if nodes.empty?
        return nodes.first if nodes.length == 1

        Math::Formula.new(nodes)
      end

      # --- symbols -------------------------------------------------------

      def symbol_for_char(char)
        Utility.symbols_class(Utility.string_to_html_entity(char), lang: :mathml)
      end

      def letter_node(char)
        if char.match?(/\A[A-Za-z]\z/)
          Math::Symbols::Symbol.new(char)
        else
          symbol_for_char(char)
        end
      end

      def ident_node(name, position)
        return symbol_for_name(name) if SymbolName.key?(name)
        return operator_node(name) if Constants::OPERATORS.key?(name)
        return space_node(name) if Constants::SPACES.key?(name)

        case name
        when "dif" then return Math::Symbols::Symbol.new("d")
        when "Dif" then return Math::Symbols::Symbol.new("D")
        when "none" then return nil
        end

        if Constants::FUNCTIONS.key?(name) || Constants::ACCENTS.key?(name)
          error("function `#{name}` requires arguments", position, "missing-arguments")
        end
        error("unknown variable: `#{name}`", position, "unknown-identifier")
      end

      def symbol_for_name(name)
        symbol_for_char(SymbolName.fetch(name))
      end

      def operator_node(name)
        class_name = Constants::OPERATORS.fetch(name)
        return Math::Symbols::Symbol.new(name) if class_name.nil?

        Math::Function.const_get(class_name).new
      end

      def space_node(name)
        entity = Constants::SPACES.fetch(name)
        symbol_for_char(Utility.html_entity_to_unicode(entity))
      end

      def paren_node(char)
        name = Constants::PAREN_OPEN[char] || Constants::PAREN_CLOSE[char]
        return Math::Symbols::Paren.const_get(name).new if name

        Math::Symbols::Symbol.new(char)
      end

      def paren_node_or_nil(char)
        char.nil? ? nil : paren_node(char)
      end

      def prime_node(count)
        case count
        when 1 then Math::Symbols::Prime.new
        when 2 then Math::Symbols::Dprime.new
        when 3 then Math::Symbols::Ppprime.new
        when 4 then Math::Symbols::Pppprime.new
        else
          Math::Formula.new(Array.new(count) { Math::Symbols::Prime.new })
        end
      end

      # --- structures ----------------------------------------------------

      def fenced_node(node)
        body = map_sequence(node.body.items)
        Math::Function::Fenced.new(paren_node(node.open), body,
                                   paren_node(node.close))
      end

      def frac_node(node)
        Math::Function::Frac.new(collapse(map_item(node.numerator)),
                                 collapse(map_item(node.denominator)))
      end

      def root_node(node)
        radicand = collapse(map_item(node.radicand))
        case node.kind
        when "√" then Math::Function::Sqrt.new(radicand)
        when "∛" then Math::Function::Root.new(Math::Number.new("3"), radicand)
        when "∜" then Math::Function::Root.new(Math::Number.new("4"), radicand)
        else error("unsupported root `#{node.kind}`", 0, "unsupported-construct")
        end
      end

      def attach_node(node)
        base_ast = node.base
        base = collapse(map_item(base_ast))
        return nil if base.nil?

        bottom = node.bottom ? collapse(map_item(node.bottom)) : nil
        top = node.top ? collapse(map_item(node.top)) : nil
        if node.primes.to_i.positive?
          prime = prime_node(node.primes)
          top = top.nil? ? prime : Math::Formula.new([top, prime])
        end

        if base_ast.is_a?(Ast::Ident)
          limit = limit_function(base, bottom, top)
          return limit if limit

          nary = nary_function(base, bottom, top)
          return nary if nary
        end
        attach_around(base, bottom, top)
      end

      # lim, inf and log take their sub/superscripts as the binary
      # parameters of Lim/Inf/Log.
      def limit_function(base, bottom, top)
        case base
        when Math::Function::Lim, Math::Function::Inf, Math::Function::Log
          base.parameter_one = bottom
          base.parameter_two = top
          base
        end
      end

      # sum, product, integral and the n-ary symbols become the n-ary
      # function classes, whose operand is the next item of the sequence.
      def nary_function(base, bottom, top)
        case base
        when Math::Symbols::Sum then Math::Function::Sum.new(bottom, top, nil)
        when Math::Symbols::Prod then Math::Function::Prod.new(bottom, top, nil)
        when Math::Symbols::Int then Math::Function::Int.new(bottom, top, nil)
        when Math::Symbols::Oint then Math::Function::Oint.new(bottom, top, nil)
        else
          return nil unless base.is_a?(Math::Symbols::Symbol) && base.is_nary_symbol?

          Math::Function::Nary.new(base, bottom, top, nil)
        end
      end

      def attach_around(base, bottom, top)
        if bottom && top
          Math::Function::PowerBase.new(base, bottom, top)
        elsif bottom
          Math::Function::Base.new(base, bottom)
        elsif top
          Math::Function::Power.new(base, top)
        else
          base
        end
      end

      def nary_consumer?(node)
        nary = node.is_a?(Math::Function::Sum) ||
          node.is_a?(Math::Function::Prod) ||
          node.is_a?(Math::Function::Int) ||
          node.is_a?(Math::Function::Oint)
        (nary && node.parameter_three.nil?) ||
          (node.is_a?(Math::Function::Nary) && node.parameter_four.nil?)
      end

      def operator_consumer?(node)
        node.is_a?(Math::Function::UnaryFunction) &&
          node.parameter_one.nil? &&
          OPERATOR_CLASSES.key?(node.class.name.split("::").last)
      end

      def assign_operand(node, operand)
        if node.is_a?(Math::Function::Nary)
          node.parameter_four = operand
        else
          node.parameter_three = operand
        end
      end

      # --- calls ---------------------------------------------------------

      def call_node(node)
        name = node.callee
        return call_accent(node) if Constants::ACCENTS.key?(name)

        case name
        when "accent" then call_accent_generic(node)
        when "frac" then call_frac(node)
        when "sqrt" then call_sqrt(node)
        when "root" then call_root(node)
        when "mat" then call_mat(node)
        when "vec" then call_vec(node)
        when "cases" then call_cases(node)
        when "binom" then call_binom(node)
        when "attach" then call_attach(node)
        when "abs" then call_abs(node)
        when "norm" then call_norm(node)
        when "floor" then call_floor(node)
        when "ceil" then call_ceil(node)
        when "round" then call_round(node)
        when "cancel" then call_cancel(node)
        when "lr" then call_lr(node)
        when "mid" then call_mid(node)
        when "stretch" then call_stretch(node)
        when "scripts" then call_scripts(node)
        when "limits" then call_limits(node)
        when "display" then call_display(node)
        when "inline" then call_inline(node)
        when "script" then call_script(node)
        when "sscript" then call_sscript(node)
        when "underline" then call_underline(node)
        when "overline" then call_overline(node)
        when *FONT_FUNCTIONS.keys then call_font(node, name)
        when "class" then call_class(node)
        when "op" then call_op(node)
        when "primes" then call_primes(node)
        when "underbrace" then call_underbrace(node)
        when "overbrace" then call_overbrace(node)
        when *UNSUPPORTED_BRACKETS
          error("#{name} is not supported", node.position,
                "unsupported-function")
        else
          error("unsupported Typst function `#{name}`", node.position,
                "unsupported-function")
        end
      end

      def call_frac(node)
        args = flat_args(node)
        ensure_arity!(node, "frac", args, 2)
        Math::Function::Frac.new(map_arg(args[0]), map_arg(args[1]))
      end

      def call_sqrt(node)
        args = flat_args(node)
        ensure_arity!(node, "sqrt", args, 1)
        Math::Function::Sqrt.new(map_arg(args[0]))
      end

      def call_root(node)
        args = flat_args(node)
        ensure_arity!(node, "root", args, 2)
        index = map_arg(args[0])
        radicand = map_arg(args[1])
        if index.nil?
          Math::Function::Sqrt.new(radicand)
        else
          Math::Function::Root.new(index, radicand)
        end
      end

      def call_mat(node)
        rows = matrix_rows(node, single_row: true)
        open_char, close_char = table_delimiters(node, "(", ")")
        matrix_table(rows, open_char, close_char)
      end

      def call_vec(node)
        rows = vector_rows(node)
        open_char, close_char = table_delimiters(node, "(", ")")
        matrix_table(rows, open_char, close_char)
      end

      def call_cases(node)
        rows = case_rows(node)
        open_char, close_char = table_delimiters(node, "{", "}")
        Math::Function::Table::Cases.new(rows, paren_node_or_nil(open_char),
                                         paren_node_or_nil(close_char))
      end

      def call_binom(node)
        args = flat_args(node)
        if args.length < 2
          error("binom expects an upper and a lower argument", node.position,
                "wrong-arity")
        end

        upper = map_arg(args[0])
        lower_args = args[1..].map { |arg| map_arg(arg) }
        lower = join_with_commas(lower_args)
        rows = [
          Math::Function::Tr.new([Math::Function::Td.new([upper].compact)]),
          Math::Function::Tr.new([Math::Function::Td.new(lower)]),
        ]
        Math::Function::Table.new(rows, Math::Symbols::Paren::Lcurly.new,
                                  Math::Symbols::Paren::Rcurly.new)
      end

      def call_attach(node)
        args = flat_args(node)
        ensure_arity!(node, "attach", args, 1)
        base = map_arg(args[0])
        named = node.args.named
        if named.keys.any? { |key| CORNER_ATTACHMENTS.include?(key) }
          error("corner attachments are not supported", node.position,
                "unsupported-attachment")
        end

        top = named["t"] ? map_arg(named["t"]) : nil
        bottom = named["b"] ? map_arg(named["b"]) : nil
        if top && bottom
          Math::Function::Underover.new(base, bottom, top)
        elsif top
          Math::Function::Overset.new(top, base)
        elsif bottom
          Math::Function::Underset.new(bottom, base)
        else
          base
        end
      end

      def call_accent(node)
        body = map_arg(flat_args(node)[0])
        kind = Constants::ACCENTS.fetch(node.callee)
        accent_node(kind, body, node)
      end

      def call_abs(node) = unary_class(Math::Function::Abs, node, "abs")
      def call_norm(node) = unary_class(Math::Function::Norm, node, "norm")
      def call_floor(node) = unary_class(Math::Function::Floor, node, "floor")
      def call_ceil(node) = unary_class(Math::Function::Ceil, node, "ceil")

      def call_round(node)
        body = unary_arg(node, "round")
        Math::Function::Fenced.new(
          Math::Symbols::Paren::Lfloor.new, [body].compact,
          Math::Symbols::Paren::Rceil.new
        )
      end

      def call_cancel(node)
        body = unary_arg(node, "cancel")
        Math::Function::Cancel.new(body)
      end

      def call_lr(node) = unary_arg(node, "lr")

      def call_mid(node) = unary_arg(node, "mid")
      def call_stretch(node) = unary_arg(node, "stretch")
      def call_scripts(node) = unary_arg(node, "scripts")
      def call_limits(node) = unary_arg(node, "limits")
      def call_display(node) = unary_arg(node, "display")
      def call_inline(node) = unary_arg(node, "inline")
      def call_script(node) = unary_arg(node, "script")
      def call_sscript(node) = unary_arg(node, "sscript")
      def call_underline(node) = unary_class(Math::Function::Ul, node, "underline")

      def call_overline(node)
        body = unary_arg(node, "overline")
        Math::Function::Bar.new(body)
      end

      def call_font(node, name)
        klass = Math::Function::FontStyle.const_get(FONT_FUNCTIONS.fetch(name))
        font_node(klass, node, name)
      end

      def call_class(node)
        args = flat_args(node)
        ensure_arity(node, "class", args, 2)
        map_arg(args[1])
      end

      def call_op(node)
        args = flat_args(node)
        ensure_arity(node, "op", args, 1)
        value = args[0].is_a?(Ast::Sequence) && args[0].items.length == 1 ? args[0].items[0] : args[0]
        unless value.is_a?(Ast::Str)
          error("unsupported op argument", node.position, "unsupported-argument")
        end

        Math::Function::Text.new(value.value)
      end

      def call_primes(node)
        args = flat_args(node)
        ensure_arity(node, "primes", args, 1)
        count = args[0].is_a?(Ast::Sequence) && args[0].items.length == 1 ? args[0].items[0] : nil
        unless count.is_a?(Ast::Number) && count.value.match?(/\A[0-9]+\z/)
          error("primes expects an integer", node.position, "unsupported-argument")
        end

        prime_node(count.value.to_i)
      end

      def call_underbrace(node)
        brace_call(node, Math::Function::Ubrace, :Base, "underbrace")
      end

      def call_overbrace(node)
        brace_call(node, Math::Function::Obrace, :Power, "overbrace")
      end

      def call_accent_generic(node)
        args = flat_args(node)
        ensure_arity!(node, "accent", args, 2)
        body = map_arg(args[0])
        kind = accent_kind(args[1], node)
        accent_node(kind, body, node)
      end

      def brace_call(node, klass, wrapper, name)
        args = flat_args(node)
        if args.empty? || args.length > 2
          error("#{name} expects one or two arguments, got #{args.length}",
                node.position, "wrong-arity")
        end
        body = klass.new(map_arg(args[0]))
        annotation = args.length > 1 ? map_arg(args[1]) : nil
        return body if annotation.nil?

        Math::Function.const_get(wrapper).new(body, annotation)
      end

      # --- call helpers --------------------------------------------------

      def flat_args(node)
        node.args.positional.flat_map do |entry|
          entry.is_a?(Ast::Row) ? entry.cells : [entry]
        end
      end

      def map_arg(ast)
        ast.is_a?(Ast::Code) ? code_arg(ast) : collapse(map_item(ast))
      end

      def code_arg(ast)
        error("unsupported code argument `#{ast.text}`", ast.position,
              "unsupported-code")
      end

      def unary_arg(node, name)
        args = flat_args(node)
        ensure_arity!(node, name, args, 1)
        map_arg(args[0])
      end

      def unary_class(klass, node, name)
        klass.new(unary_arg(node, name))
      end

      def font_node(klass, node, name)
        klass.new(unary_arg(node, name))
      end

      def ensure_arity!(node, name, args, count)
        return if args.length == count

        error("#{name} expects #{count} argument#{'s' unless count == 1}, got #{args.length}",
              node.position, "wrong-arity")
      end
      alias ensure_arity ensure_arity!

      # Splits a matrix-like call's arguments into rows of Td cells.
      def matrix_rows(node, single_row:)
        entries = node.args.positional
        row_asts =
          if entries.any?(Ast::Row)
            entries.map { |entry| entry.is_a?(Ast::Row) ? entry.cells : [entry] }
          elsif single_row && !entries.empty?
            [entries]
          else
            entries.zip
          end
        row_asts.map { |cells| table_row(cells) }
      end

      def vector_rows(node)
        entries = node.args.positional
        cells = entries.flat_map { |entry| entry.is_a?(Ast::Row) ? entry.cells : [entry] }
        cells.map { |cell| table_row([cell]) }
      end

      def case_rows(node)
        entries = node.args.positional
        branches = entries.flat_map { |entry| entry.is_a?(Ast::Row) ? entry.cells : [entry] }
        branches.map do |branch|
          items = branch.is_a?(Ast::Sequence) ? branch.items : [branch]
          table_row_from_items(split_align(items).map { |cell| Ast::Sequence.new(cell) })
        end
      end

      def split_align(items)
        cells = [[]]
        items.each do |item|
          if item.is_a?(Ast::Align)
            cells << []
          else
            cells.last << item
          end
        end
        cells
      end

      def table_row(cells)
        tds = cells.map { |cell| Math::Function::Td.new(map_arg_nodes(cell)) }
        Math::Function::Tr.new(tds)
      end

      def table_row_from_items(cells)
        tds = cells.map { |cell| Math::Function::Td.new(map_arg_nodes(cell)) }
        Math::Function::Tr.new(tds)
      end

      def map_arg_nodes(ast)
        return [] if ast.nil?

        if ast.is_a?(Ast::Sequence)
          map_sequence(ast.items)
        else
          node = map_item(ast)
          node.nil? ? [] : [node]
        end
      end

      def join_with_commas(nodes)
        nodes = nodes.compact
        return [] if nodes.empty?
        return [nodes.first] if nodes.length == 1

        result = []
        nodes.each_with_index do |node, index|
          result << Math::Symbols::Comma.new if index.positive?
          if node.is_a?(Math::Formula)
            result.concat(node.value)
          else
            result << node
          end
        end
        result
      end

      def table_delimiters(node, default_open, default_close)
        delim = node.args.named["delim"]
        return [default_open, default_close] if delim.nil?

        case delim
        when Ast::Code
          code_delimiters(delim, node)
        when Ast::Sequence
          single = delim.items.length == 1 ? delim.items.first : nil
          case single
          when Ast::Str, Ast::Symbol
            [single.value, infer_close(single.value, node)]
          when Ast::Ident
            return [nil, nil] if single.name == "none"

            char_for_delim_ident(single.name, node)
          else
            error("unsupported delim argument", node.position,
                  "unsupported-argument")
          end
        else
          error("unsupported delim argument", node.position,
                "unsupported-argument")
        end
      end

      def char_for_delim_ident(name, node)
        char = SymbolName[name]
        error("unsupported delim argument", node.position, "unsupported-argument") unless char

        [char, infer_close(char, node)]
      end

      def code_delimiters(code, node)
        if code.text == "#none"
          [nil, nil]
        elsif code.text.start_with?("#(") && (strings = code_strings(code.text)).any?
          [strings[0], strings[1] || infer_close(strings[0], node)]
        else
          error("unsupported delim argument `#{code.text}`", node.position,
                "unsupported-argument")
        end
      end

      def code_strings(text)
        text.scan(/"((?:[^"\\]|\\.)*)"/).flatten.map do |raw|
          raw.gsub(/\\(.)/, '\1')
        end
      end

      def infer_close(open, node)
        close = Constants::DELIMITER_PAIRS[open]
        if close.nil? && open.length == 1
          begin
            close = (open.ord + 1).chr(Encoding::UTF_8)
          rescue RangeError
            close = nil
          end
        end
        unless close
          error("no matching closing delimiter for `#{open}`", node.position,
                "unsupported-argument")
        end
        close
      end

      def matrix_table(rows, open_char, close_char)
        case [open_char, close_char]
        when [nil, nil]
          Math::Function::Table::Matrix.new(rows, nil, nil)
        when ["(", ")"]
          Math::Function::Table::Pmatrix.new(rows, paren_node("("), paren_node(")"))
        when ["[", "]"]
          Math::Function::Table::Bmatrix.new(rows, paren_node("["), paren_node("]"))
        when ["|", "|"]
          Math::Function::Table::Vmatrix.new(rows, paren_node("|"), paren_node("|"))
        else
          Math::Function::Table.new(rows, paren_node(open_char), paren_node(close_char))
        end
      end

      def accent_kind(arg, node)
        if arg.is_a?(Ast::Sequence) && arg.items.length == 1
          item = arg.items.first
          if item.is_a?(Ast::Ident)
            return Constants::ACCENTS[item.name] if Constants::ACCENTS.key?(item.name)
            return accent_kind_for_char(SymbolName[item.name], node) if SymbolName.key?(item.name)
          end
          case item
          when Ast::Str, Ast::Symbol, Ast::Shorthand, Ast::Letter
            return accent_kind_for_char(item.value, node)
          end
        end
        error("unsupported accent argument", node.position, "unsupported-argument")
      end

      def accent_kind_for_char(char, node)
        return COMBINING_ACCENTS[char] if COMBINING_ACCENTS.key?(char)
        return Constants::ACCENT_MARKS[char] if Constants::ACCENT_MARKS.key?(char)

        chars = char.to_s.chars
        if chars.length == 1
          return COMBINING_ACCENTS[chars[0]] if COMBINING_ACCENTS.key?(chars[0])
          return Constants::ACCENT_MARKS[chars[0]] if Constants::ACCENT_MARKS.key?(chars[0])
        end
        error("unsupported accent `#{char}`", node.position, "unsupported-argument")
      end

      def accent_node(kind, body, node)
        klass = ACCENT_CLASSES[kind]
        return Math::Function.const_get(klass).new(body) if klass

        entity = ACCENT_ENTITIES[kind]
        error("unsupported accent `#{kind}`", node.position, "unsupported-argument") unless entity

        Math::Function::Overset.new(Math::Symbols::Symbol.new(entity), body)
      end

      def error(message, position, category)
        raise ParseError.new(message, source: @source,
                                      char_offset: position,
                                      category: category)
      end
    end
  end
end
