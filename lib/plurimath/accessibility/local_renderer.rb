# frozen_string_literal: true

module Plurimath
  module Accessibility
    # Walks the shared Plurimath::Math model and delegates each construct to
    # vocabulary hooks implemented by LocalSpeech and LocalBraille. The
    # supported core constructs are numbers, identifiers, operators,
    # fractions, roots, scripts, fences, functions, matrices, n-ary
    # operators, text, line breaks and uncertainty results. Any other node
    # falls back to its AsciiMath (then UnicodeMath) linear form so content
    # is never silently dropped.
    class LocalRenderer
      SEPARATOR = " "

      def initialize(formula)
        @formula = formula
      end

      def render
        normalize(render_node(@formula))
      end

      private

      def render_node(node)
        case node
        when nil then nil
        when Array then sequence(node)
        when String then text(node)
        else render_core(node)
        end
      end

      def render_core(node)
        return sequence(node.value) if node.is_a?(Math::Formula)
        return number(node.value.to_s) if node.is_a?(Math::Number)
        return identifier(symbol_token(node)) if node.is_a?(Math::Symbols::Symbol)

        name = node.class.name.to_s.split("::").last
        case name
        when "Frac", "Over", "Sqrt", "Root"
          render_fraction_or_root(node, name)
        when "Power", "PowerBase", "Base"
          render_script(node, name)
        when "Fenced", "Table"
          render_enclosure(node, name)
        when "Sum", "Prod", "Int", "Oint", "Nary"
          render_nary(node, name)
        when "Lim", "Limits", "Log", "Inf"
          render_scripted_operator(node, name)
        when "Overset", "Underset", "Stackrel"
          render_decorator(node, name)
        when "Intent", "Semantics", "Arg", "Color", "FontStyle"
          render_wrapper(node, name)
        else
          render_leaf(node, name)
        end
      end

      def render_fraction_or_root(node, name)
        return square_root(render_node(node.parameter_one)) if name == "Sqrt"

        if name == "Root"
          return root(render_node(node.parameter_two),
                      render_node(node.parameter_one))
        end

        fraction(render_node(node.parameter_one),
                 render_node(node.parameter_two))
      end

      def render_script(node, name)
        case name
        when "Power"
          power(render_node(node.parameter_one), render_node(node.parameter_two))
        when "PowerBase"
          subsup(render_node(node.parameter_one),
                 render_node(node.parameter_two),
                 render_node(node.parameter_three))
        else
          subscript(render_node(node.parameter_one),
                    render_node(node.parameter_two))
        end
      end

      def render_enclosure(node, name)
        name == "Fenced" ? fenced(node) : matrix(node)
      end

      def render_nary(node, name)
        return generic_nary(node) if name == "Nary"

        kinds = { "Sum" => "sum", "Prod" => "product", "Int" => "integral",
                  "Oint" => "contour integral" }
        nary(kinds.fetch(name), render_node(node.parameter_one),
             render_node(node.parameter_two), render_node(node.parameter_three))
      end

      def render_scripted_operator(node, name)
        case name
        when "Lim"
          limit(render_node(node.parameter_one), render_node(node.parameter_two))
        when "Limits"
          scripts(render_node(node.parameter_one),
                  render_node(node.parameter_two),
                  render_node(node.parameter_three))
        when "Log"
          scripts("logarithm", render_node(node.parameter_one),
                  render_node(node.parameter_two))
        else
          scripts("infimum", render_node(node.parameter_one),
                  render_node(node.parameter_two))
        end
      end

      def render_decorator(node, name)
        base = render_node(node.parameter_two)
        script = render_node(node.parameter_one)
        name == "Underset" ? underset(base, script) : overset(base, script)
      end

      def render_wrapper(node, name)
        name == "Color" ? render_node(node.parameter_two) : render_node(node.parameter_one)
      end

      def render_leaf(node, name)
        case name
        when "Abs"
          function("absolute value", render_nodes(node.parameter_one))
        when "Text", "Mbox", "Ms"
          text(text_content(node))
        when "Linebreak"
          linebreak
        when "Left"
          delimiter(node.parameter_one, :left)
        when "Right"
          delimiter(node.parameter_one, :right)
        when "Uncertainty"
          uncertainty(node)
        when "Tr", "Td"
          render_nodes(node.parameter_one)
        else
          render_fallback_class(node)
        end
      end

      def render_fallback_class(node)
        return matrix(node) if node.is_a?(Math::Function::Table)
        return render_node(node.parameter_one) if node.is_a?(Math::Function::FontStyle)
        return unary(node) if node.is_a?(Math::Function::UnaryFunction)
        return binary(node) if node.is_a?(Math::Function::BinaryFunction)
        return ternary(node) if node.is_a?(Math::Function::TernaryFunction)
        return generic_nary(node) if node.is_a?(Math::Function::Nary)

        fallback(node)
      end

      # --- shared construct helpers -------------------------------------

      def unary(node)
        function(Vocabulary.function_word(node.class_name),
                 function_argument(node))
      end

      def function_argument(node)
        argument = node.parameter_one
        if argument.is_a?(Math::Function::Fenced)
          render_nodes(argument.parameter_two)
        else
          render_nodes(argument)
        end
      end

      def binary(node)
        name = Vocabulary.function_word(node.class_name)
        binary_operation(name, render_node(node.parameter_one),
                         render_node(node.parameter_two))
      end

      def ternary(node)
        sequence([node.parameter_one, node.parameter_two, node.parameter_three])
      end

      def generic_nary(node)
        kind = nary_operator_word(node.parameter_one)
        nary(kind, render_node(node.parameter_two),
             render_node(node.parameter_three),
             render_node(node.parameter_four))
      end

      def nary_operator_word(operator)
        return "n-ary operator" if operator.nil?

        token = if operator.is_a?(Math::Symbols::Symbol)
                  symbol_token(operator)
                else
                  operator.to_s
                end
        Vocabulary.nary_word(token)
      end

      def fenced(node)
        content = render_nodes(node.parameter_two)
        open_word = fence_word_for(node.parameter_one)
        close_word = fence_word_for(node.parameter_three)
        fence(open_word, content, close_word)
      end

      def fence_word_for(value)
        token = delimiter_token(value)
        token && Vocabulary.fence_word(token)
      end

      def delimiter(value, side)
        token = delimiter_token(value)
        word = token ? Vocabulary.delimiter_word(token, side) : nil
        delimiter_mark(word)
      end

      def matrix(node)
        rows = Array(node.value).map { |row| matrix_row(row) }
        open_word = fence_word_for(node.open_paren)
        close_word = fence_word_for(node.close_paren)
        matrix_body(rows, open_word, close_word)
      end

      def matrix_row(row)
        return [render_node(row)] unless row.is_a?(Math::Function::Tr)

        cells = row.parameter_one
        cells = [cells] unless cells.is_a?(Array)
        cells.map do |cell|
          if cell.is_a?(Math::Function::Td)
            render_nodes(cell.parameter_one)
          else
            render_node(cell)
          end
        end
      end

      def text_content(node)
        content = begin
          node.to_html
        rescue StandardError
          node.parameter_one
        end
        Utility.html_entity_to_unicode(content.to_s)
      end

      def uncertainty(node)
        unless %i[standard expanded coverage_interval].include?(node.category)
          return fallback(node)
        end

        phrase = Vocabulary.uncertainty_phrase(
          value: uncertainty_number(node.value),
          magnitude: uncertainty_number(node.magnitude),
          factor: uncertainty_number(node.coverage_factor),
          probability: uncertainty_number(node.coverage_probability),
          lower: uncertainty_number(node.lower),
          upper: uncertainty_number(node.upper),
          unit: render_node(node.unit),
        )
        uncertainty_rendered(phrase)
      end

      def uncertainty_number(value)
        return nil if value.nil?

        value.is_a?(Math::Number) ? number(value.value.to_s) : render_node(value)
      end

      def fallback(node)
        linear = linear_form(node)
        fallback_text(Utility.html_entity_to_unicode(linear))
      end

      def linear_form(node)
        text = begin
          node.to_asciimath(options: {})
        rescue StandardError
          nil
        end
        if text.nil? || text.to_s.empty?
          text = begin
            node.to_unicodemath(options: {})
          rescue StandardError
            nil
          end
        end
        text = node.class.name.to_s.split("::").last if text.nil? || text.to_s.empty?
        text.to_s
      end

      # --- shared formatting helpers ------------------------------------

      def symbol_token(node)
        raw = node.to_unicodemath.to_s
        raw = node.value.to_s if raw.empty?
        raw = raw.delete_prefix("\\")
        Utility.html_entity_to_unicode(raw)
      end

      def delimiter_token(value)
        return nil if value.nil?
        return symbol_token(value) if value.is_a?(Math::Symbols::Symbol)

        value.to_s.delete_prefix("\\")
      end

      def render_nodes(value)
        return nil if value.nil?

        value.is_a?(Array) ? sequence(value) : render_node(value)
      end

      def sequence(nodes)
        parts = Array(nodes).filter_map { |item| render_node(item) }
        parts.map!(&:to_s)
        parts.reject!(&:empty?)
        parts.join(SEPARATOR)
      end

      def normalize(text)
        text.to_s.gsub(/[ \t\r\n]+/, " ").strip
      end
    end
  end
end
