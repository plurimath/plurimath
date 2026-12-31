# frozen_string_literal: true

module Plurimath
  class Typst
    # Writes a Plurimath::Math::Formula as Typst math source (bare equation
    # content; wrap it in `$...$` or `$ ... $` in a Typst document).
    #
    # Rendering follows Typst's math grammar: fractions as `a/b`, roots and
    # accents as function calls, scripts with `_` and `^`, primes with `'`,
    # n-ary operators with `_`/`^` limits, matrices as `mat(...)` and case
    # distinctions as `cases(...)`. Formulas built by Typst::Parser write
    # back to the same constructs; other notations map onto the closest
    # Typst construct where the model allows.
    class Writer
      PREC_SEQ = 0
      PREC_FRAC = 1
      PREC_SCRIPT = 2
      PREC_ATOM = 3

      WRITER_SYMBOLS = SymbolTable::WRITER_SYMBOLS
      ESCAPES = Constants::WRITER_ESCAPES
      LITERALS = Constants::WRITER_LITERALS
      SPACE_CHARS = Plurimath.shareable({
        "\u2009" => "thin",
        "\u205f" => "med",
        "\u2004" => "thick",
        "\u2003" => "quad",
        "\u200a" => "hair",
        "\u2005" => "quarter",
        "\u2006" => "sixth",
        "\u2002" => "en",
        "\u2003\u2003" => "wide",
      }.freeze)
      INVISIBLES = Plurimath.shareable(
        ["&#x2061;", "&#x2062;", "&#x2063;", "&#x2064;",
         "\u2061", "\u2062", "\u2063", "\u2064"].freeze,
      )

      # Predefined Typst text operators by Formula class name.
      OPERATOR_CLASSES = Plurimath.shareable(
        Constants::OPERATORS.values.compact.to_h do |name|
          [name, Constants::OPERATORS.key(name).downcase]
        end.freeze,
      )

      FONT_STYLES = Plurimath.shareable({
        "DoubleStruck" => "bb",
        "Bold" => "bold",
        "Italic" => "italic",
        "Normal" => "upright",
        "SansSerif" => "sans",
        "Monospace" => "mono",
        "Fraktur" => "frak",
        "Script" => "cal",
      }.freeze)
      NESTED_FONT_STYLES = Plurimath.shareable({
        "BoldItalic" => %w[bold italic],
        "BoldFraktur" => %w[bold frak],
        "BoldScript" => %w[bold cal],
        "BoldSansSerif" => %w[bold sans],
        "SansSerifItalic" => %w[italic sans],
        "SansSerifBoldItalic" => %w[bold italic sans],
      }.freeze)

      ACCENT_CALLS = Plurimath.shareable({
        "Hat" => "hat",
        "Tilde" => "tilde",
        "Bar" => "overline",
        "Dot" => "dot",
        "Ddot" => "dot.double",
        "Vec" => "arrow",
        "Overleftrightarrow" => "arrow.l.r",
        "Ul" => "underline",
      }.freeze)

      NARY_OPERATORS = Plurimath.shareable({
        "Sum" => "sum",
        "Prod" => "product",
        "Int" => "integral",
        "Oint" => "integral.cont",
      }.freeze)

      LEFT_DELIMITERS = Plurimath.shareable({
        "(" => "(",
        "[" => "[",
        "\\{" => "{",
        "{" => "{",
        "|" => "|",
        "\\|" => "|",
        "\\Vert" => "‖",
        "\\lVert" => "‖",
        "\\langle" => "⟨",
        "\\lfloor" => "⌊",
        "\\lceil" => "⌈",
        "." => "",
        "\\." => "",
      }.freeze)
      RIGHT_DELIMITERS = Plurimath.shareable({
        ")" => ")",
        "]" => "]",
        "\\}" => "}",
        "}" => "}",
        "|" => "|",
        "\\|" => "|",
        "\\Vert" => "‖",
        "\\rVert" => "‖",
        "\\rangle" => "⟩",
        "\\rfloor" => "⌋",
        "\\rceil" => "⌉",
        "." => "",
        "\\." => "",
      }.freeze)

      def initialize(options: {})
        @options = options || {}
      end

      def serialize(formula, options: {})
        @options = options || @options
        render(formula)
      end

      private

      # --- entry rendering -----------------------------------------------

      def render(node)
        return "" if node.nil?

        case node
        when Math::Formula then render_sequence(node.value)
        when ::Array then render_sequence(node)
        when Math::Number then node.value.to_s
        when Math::Function::Text then render_text(node)
        when Math::Function::Linebreak then "\\"
        when Math::Function::Fenced then render_fenced(node)
        when Math::Function::Frac, Math::Function::Over then render_frac(node)
        when Math::Function::Sqrt then render_call("sqrt", node.parameter_one)
        when Math::Function::Root then render_root(node)
        when Math::Function::Sum, Math::Function::Prod, Math::Function::Int,
             Math::Function::Oint then render_nary_class(node)
        when Math::Function::Nary then render_nary(node)
        when Math::Function::Underover then render_underover(node)
        when Math::Function::Overset then render_overset(node)
        when Math::Function::Underset then render_underset(node)
        when Math::Function::Stackrel then render_stackrel(node)
        when Math::Function::Mod then render_mod(node)
        when Math::Function::Lim, Math::Function::Inf,
             Math::Function::Log then render_limit(node)
        when Math::Function::Left then render_left(node)
        when Math::Function::Right then render_right(node)
        when Math::Function::Table then render_table(node)
        else
          render_node(node)
        end
      end

      def render_node(node)
        case node
        when Math::Symbols::Symbol then render_symbol(node)
        when Math::Function::Power, Math::Function::Base,
             Math::Function::PowerBase then render_script(node)
        when Math::Function::FontStyle then render_font(node)
        when Math::Function::Cancel then render_call("cancel", node.parameter_one)
        when Math::Function::Abs then render_call("abs", node.parameter_one)
        when Math::Function::Norm then render_call("norm", node.parameter_one)
        when Math::Function::Floor then render_call("floor", node.parameter_one)
        when Math::Function::Ceil then render_call("ceil", node.parameter_one)
        when Math::Function::Obrace then render_brace("overbrace", node.parameter_one)
        when Math::Function::Ubrace then render_brace("underbrace", node.parameter_one)
        when Math::Function::Fenced then render_fenced(node)
        when Math::Function::Frac, Math::Function::Over then render_frac(node)
        when Math::Function::Sqrt then render_call("sqrt", node.parameter_one)
        when Math::Function::Root then render_root(node)
        when Math::Function::Table then render_table(node)
        when Math::Function::Text then render_text(node)
        when Math::Function::Linebreak then "\\"
        else
          render_accent_or_operator(node)
        end
      end

      def render_accent_or_operator(node)
        name = class_name(node)
        if ACCENT_CALLS.key?(name)
          return render_call(ACCENT_CALLS.fetch(name), node.parameter_one)
        end

        if node.is_a?(Math::Function::UnaryFunction)
          operator = OPERATOR_CLASSES[name]
          return render_operator_call(operator, node.parameter_one) if operator
        end

        unsupported!(node)
      end

      def unsupported!(node)
        raise UnsupportedError.new(
          "Typst has no equivalent for #{node.class.name}", :typst
        )
      end

      def class_name(node)
        node.class.name.split("::").last
      end

      # --- sequences -----------------------------------------------------

      def render_sequence(nodes)
        parts = []
        Array(nodes).each do |node|
          next if node.nil?

          count = prime_count(node)
          if count.positive? && !parts.empty?
            parts[-1] = "#{parts.last}#{"'" * count}"
            next
          end

          text = render(node)
          parts << text unless text.empty?
        end
        parts.join(" ")
      end

      def render_child(node, required)
        text = render(node)
        return text if precedence(node) >= required

        "(#{text})"
      end

      # A fraction operand or script operand: Typst removes one layer of
      # grouping parentheses around these operands (math_unparen), so a
      # visible round-fenced expression needs a second layer to survive.
      def collapsed_operand(node)
        if round_fenced?(node)
          "(#{render(node)})"
        else
          render_child(node, PREC_ATOM)
        end
      end

      def precedence(node)
        case node
        when Math::Formula then sequence_precedence(node.value)
        when ::Array then sequence_precedence(node)
        when Math::Function::Frac, Math::Function::Over then PREC_FRAC
        when Math::Function::Power, Math::Function::Base,
             Math::Function::PowerBase, Math::Function::Lim,
             Math::Function::Inf, Math::Function::Log
          PREC_SCRIPT
        when Math::Function::Sum, Math::Function::Prod, Math::Function::Int,
             Math::Function::Oint, Math::Function::Nary
          PREC_SEQ
        when Math::Function::UnaryFunction then unary_precedence(node)
        else
          PREC_ATOM
        end
      end

      def sequence_precedence(values)
        values = values.compact
        return PREC_ATOM if values.empty?
        return precedence(values.first) if values.length == 1

        PREC_SEQ
      end

      def unary_precedence(node)
        if OPERATOR_CLASSES.key?(class_name(node)) && !node.parameter_one.nil?
          PREC_SEQ
        else
          PREC_ATOM
        end
      end

      # --- symbols -------------------------------------------------------

      def render_symbol(node)
        if node.instance_of?(Math::Symbols::Symbol) &&
            node.value.is_a?(String) && Constants::OPERATOR_NAMES.key?(node.value)
          return node.value
        end
        return "prime" if node.is_a?(Math::Symbols::Sprime)

        char = symbol_char(node)
        return "" if char.nil? || char.empty?

        if node.is_a?(Math::Symbols::Paren) &&
            !node.is_a?(Math::Symbols::Paren::Vert) &&
            !node.is_a?(Math::Symbols::Paren::Norm)
          return "\\#{char}"
        end

        symbolize(char)
      end

      def symbol_char(node)
        return "" unless node.is_a?(Math::Symbols::Symbol)

        Utility.html_entity_to_unicode(node.to_html.to_s)
      end

      def symbolize(text)
        return "" if text.nil? || text.empty?

        decoded = Utility.html_entity_to_unicode(text)
        return "" if decoded.empty?
        return single_symbol(decoded) if decoded.length == 1

        if INVISIBLES.include?(text) || INVISIBLES.include?(decoded)
          return ""
        end

        return SPACE_CHARS[decoded] if SPACE_CHARS.key?(decoded)

        decoded.chars.map { |char| single_symbol(char) }.reject(&:empty?).join(" ")
      end

      def single_symbol(char)
        return "" if INVISIBLES.include?(char)
        return SPACE_CHARS[char] if SPACE_CHARS.key?(char)
        return ESCAPES[char] if ESCAPES.key?(char)
        return LITERALS[char] if LITERALS.key?(char)
        return WRITER_SYMBOLS[char] if WRITER_SYMBOLS.key?(char)
        return char if char.match?(/\p{L}|\p{N}/)
        return char if char.ord >= 0x80 && char.match?(/\S/) && !control_char?(char)

        "\\u{#{char.ord.to_s(16).upcase}}"
      end

      def control_char?(char)
        char.ord < 0x20 || (0x7F..0x9F).cover?(char.ord)
      end

      def round_fenced?(node)
        node.is_a?(Math::Function::Fenced) &&
          node.parameter_one.is_a?(Math::Symbols::Paren::Lround) &&
          node.parameter_three.is_a?(Math::Symbols::Paren::Rround)
      end

      # --- fractions, roots, scripts -------------------------------------

      def render_frac(node)
        numerator = fraction_operand(node.parameter_one, PREC_FRAC)
        denominator = fraction_operand(node.parameter_two, PREC_SCRIPT)
        "#{numerator}/#{denominator}"
      end

      # The `/` operator binds a left operand of fraction/script precedence
      # and a right operand parsed at script precedence; a visible round
      # fence needs a second layer because Typst removes one.
      def fraction_operand(node, required)
        if round_fenced?(node)
          "(#{render(node)})"
        else
          render_child(node, required)
        end
      end

      def render_root(node)
        index = node.parameter_one
        radicand = node.parameter_two
        return render_call("sqrt", radicand) if index.nil?

        "root(#{render(index)}, #{render(radicand)})"
      end

      def render_call(name, argument)
        "#{name}(#{render(argument)})"
      end

      def render_brace(name, body)
        "#{name}(#{render(body)})"
      end

      def render_operator_call(name, argument)
        return name if argument.nil?

        body = render(argument)
        if argument.is_a?(Math::Formula) && argument.value.compact.length > 1
          "#{name}(#{body})"
        else
          "#{name} #{body}"
        end
      end

      def render_script(node)
        if node.is_a?(Math::Function::Power) &&
            node.parameter_one.is_a?(Math::Function::Obrace)
          return "overbrace(#{render(node.parameter_one.parameter_one)}, " \
                 "#{render(node.parameter_two)})"
        end
        if node.is_a?(Math::Function::Base) &&
            node.parameter_one.is_a?(Math::Function::Ubrace)
          return "underbrace(#{render(node.parameter_one.parameter_one)}, " \
                 "#{render(node.parameter_two)})"
        end

        base = node.parameter_one
        sub, sup = script_parts(node)
        primes = prime_count(sup)
        out = String.new(base_operand(base))
        if primes.positive?
          out << ("'" * primes)
          out << "_" << collapsed_operand(sub) if sub
        else
          out << "_" << collapsed_operand(sub) if sub
          out << "^" << collapsed_operand(sup) if sup
        end
        out
      end

      def script_parts(node)
        case node
        when Math::Function::Power then [nil, node.parameter_two]
        when Math::Function::Base then [node.parameter_two, nil]
        when Math::Function::PowerBase
          [node.parameter_two, node.parameter_three]
        end
      end

      def base_operand(node)
        render_child(node, PREC_ATOM)
      end

      def prime_count(node)
        return 0 if node.nil?

        case node
        when Math::Symbols::Sprime, Math::Symbols::Prime then 1
        when Math::Symbols::Dprime, Math::Symbols::Pprime then 2
        when Math::Symbols::Ppprime then 3
        when Math::Symbols::Pppprime then 4
        when Math::Formula
          counts = node.value.map { |child| prime_count(child) }
          counts.all?(&:positive?) ? counts.sum : 0
        else 0
        end
      end

      # --- n-ary operators and limits ------------------------------------

      def render_nary_class(node)
        name = NARY_OPERATORS.fetch(class_name(node))
        render_nary_parts(name, node.parameter_one, node.parameter_two,
                          node.parameter_three)
      end

      def render_nary(node)
        operator = node.parameter_one
        name = operator.nil? ? "integral" : nary_symbol_name(operator)
        render_nary_parts(name, node.parameter_two, node.parameter_three,
                          node.parameter_four)
      end

      def nary_symbol_name(symbol)
        char = symbol_char(symbol)
        return "integral" if char.nil? || char.empty?

        name = symbolize(char)
        name.empty? ? "integral" : name
      end

      def render_nary_parts(name, sub, sup, operand)
        out = String.new(name)
        out << "_" << collapsed_operand(sub) if sub
        out << "^" << collapsed_operand(sup) if sup
        if operand
          body = render(operand)
          out << " " << body unless body.empty?
        end
        out
      end

      def render_limit(node)
        name = class_name(node).downcase
        sub = node.parameter_one
        sup = node.parameter_two
        out = String.new(name)
        out << "_" << collapsed_operand(sub) if sub
        out << "^" << collapsed_operand(sup) if sup
        out
      end

      # --- accents and attachments ---------------------------------------

      def render_overset(node)
        top = node.parameter_one
        base = node.parameter_two
        "attach(#{render(base)}, t: #{render(top)})"
      end

      def render_underset(node)
        bottom = node.parameter_one
        base = node.parameter_two
        "attach(#{render(base)}, b: #{render(bottom)})"
      end

      def render_underover(node)
        base = node.parameter_one
        bottom = node.parameter_two
        top = node.parameter_three
        "attach(#{render(base)}, b: #{render(bottom)}, t: #{render(top)})"
      end

      def render_stackrel(node)
        above = node.parameter_one
        below = node.parameter_two
        "attach(#{render(below)}, t: #{render(above)})"
      end

      def render_mod(node)
        first = node.parameter_one
        second = node.parameter_two
        return "mod" if first.nil? && second.nil?

        "#{render(first)} mod #{render(second)}".strip
      end

      # --- delimiters ----------------------------------------------------

      def render_fenced(node)
        inner = render_sequence(node.parameter_two)
        open = node.parameter_one
        close = node.parameter_three

        special = fenced_special(open, close)
        return special.call(inner) if special

        open_text = paren_text(open)
        close_text = paren_text(close)
        if open_text.nil? && close_text.nil?
          return inner
        end

        "#{open_text}#{inner}#{close_text}"
      end

      def fenced_special(open, close)
        if open.is_a?(Math::Symbols::Paren::Lfloor) &&
            close.is_a?(Math::Symbols::Paren::Rfloor)
          return ->(inner) { "floor(#{inner})" }
        end
        if open.is_a?(Math::Symbols::Paren::Lceil) &&
            close.is_a?(Math::Symbols::Paren::Rceil)
          return ->(inner) { "ceil(#{inner})" }
        end
        if open.is_a?(Math::Symbols::Paren::Vert) &&
            close.is_a?(Math::Symbols::Paren::Vert)
          return ->(inner) { "abs(#{inner})" }
        end
        if open.is_a?(Math::Symbols::Paren::Norm) &&
            close.is_a?(Math::Symbols::Paren::Norm)
          return ->(inner) { "norm(#{inner})" }
        end

        nil
      end

      def paren_text(node)
        return nil if node.nil?
        return "⟨" if node.is_a?(Math::Symbols::Paren::Langle)
        return "⟩" if node.is_a?(Math::Symbols::Paren::Rangle)

        char = symbol_char(node)
        char.nil? || char.empty? ? nil : char
      end

      def render_left(node)
        value = node.parameter_one.to_s
        LEFT_DELIMITERS.fetch(value) { symbolize(value) }
      end

      def render_right(node)
        value = node.parameter_one.to_s
        RIGHT_DELIMITERS.fetch(value) { symbolize(value) }
      end

      # --- tables --------------------------------------------------------

      def render_table(node)
        rows = Array(node.value)
        case node
        when Math::Function::Table::Cases
          render_cases(node, rows)
        when Math::Function::Table
          return render_binom(rows) if binom_table?(node, rows)

          render_mat(node, rows)
        end
      end

      def render_binom(rows)
        upper = rows[0].parameter_one.first
        lower = rows[1].parameter_one.first
        "binom(#{render(upper.parameter_one)}, #{render(lower.parameter_one)})"
      end

      def binom_table?(node, rows)
        return false unless node.instance_of?(Math::Function::Table)
        return false unless rows.length == 2
        return false unless rows.all? { |row| row.is_a?(Math::Function::Tr) && Array(row.parameter_one).length == 1 }

        open = node.open_paren
        close = node.close_paren
        (open.nil? && close.nil?) ||
          (open.is_a?(Math::Symbols::Paren::Lcurly) &&
            close.is_a?(Math::Symbols::Paren::Rcurly))
      end

      def render_cases(node, rows)
        branches = rows.map do |row|
          cells = Array(row.is_a?(Math::Function::Tr) ? row.parameter_one : row)
          cells.map { |cell| render_cell(cell) }.join(" & ")
        end
        open_text = paren_text(node.open_paren)
        close_text = paren_text(node.close_paren)
        close_text = "}" if close_text == ":}" || close_text.nil?
        delim = chars_delim_argument(open_text, close_text, "{", "}")
        "cases(#{delim}#{branches.join(', ')})"
      end

      def render_mat(node, rows)
        body = rows.map do |row|
          cells = Array(row.is_a?(Math::Function::Tr) ? row.parameter_one : row)
          cells.map { |cell| render_cell(cell) }.join(", ")
        end
        delim = mat_delim_argument(node.open_paren, node.close_paren)
        "mat(#{delim}#{body.join('; ')})"
      end

      def render_cell(cell)
        return "" if cell.nil?
        return render_sequence(cell.parameter_one) if cell.is_a?(Math::Function::Td)

        render(cell)
      end

      def mat_delim_argument(open, close)
        return "delim: #none, " if open.nil? && close.nil?

        delim_argument(open, close, "(", ")")
      end

      def delim_argument(open, close, default_open, default_close)
        chars_delim_argument(paren_text(open), paren_text(close),
                             default_open, default_close)
      end

      def chars_delim_argument(open_text, close_text, default_open,
                               default_close)
        return "" if open_text == default_open && close_text == default_close
        return "delim: #none, " if open_text.nil? && close_text.nil?

        if Constants::DELIMITER_PAIRS[open_text] == close_text
          "delim: #{quote_string(open_text)}, "
        else
          "delim: #(#{quote_string(open_text)}, #{quote_string(close_text)}), "
        end
      end

      # --- text and fonts ------------------------------------------------

      def render_text(node)
        text = Utility.html_entity_to_unicode(node.parameter_one.to_s)
        quote_string(text)
      end

      def quote_string(text)
        escaped = text.to_s
          .gsub("\\") { "\\\\" }
          .gsub("\"") { "\\\"" }
          .gsub("\n") { "\\n" }
          .gsub("\r") { "\\r" }
          .gsub("\t") { "\\t" }
        "\"#{escaped}\""
      end

      def render_font(node)
        name = class_name(node)
        body = render(node.parameter_one)
        if FONT_STYLES.key?(name)
          return "#{FONT_STYLES.fetch(name)}(#{body})"
        end

        nested = NESTED_FONT_STYLES[name]
        unsupported!(node) unless nested

        nested.reverse.inject(body) { |inner, font| "#{font}(#{inner})" }
      end
    end
  end
end
