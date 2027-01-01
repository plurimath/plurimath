# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # Parses a subset of Lean 4 statement syntax into a LeanStatement. The
    # supported surface is:
    #
    #   [import ... lines]
    #   [private|protected] (theorem|lemma) NAME BINDER* : CONCLUSION := PROOF
    #   example BINDER* : CONCLUSION := PROOF
    #   CONCLUSION
    #
    # BINDER is (names : type), {names : type} or ⦃names : type⦄ (one or
    # more whitespace-separated names). The conclusion is any expression
    # made of the common math tokens of TokenNormalizer (quantifiers,
    # implications, connectives, relations, arithmetic, function names and
    # dotted identifiers), with additive UNSUPPORTED_WORDS / symbols
    # refused as unsupported. The proof body after := is opaque (recorded
    # only as "by" or "term"); it is never parsed or checked.
    #
    # Syntax errors (unbalanced brackets, missing conclusion, malformed
    # binder group, trailing operator) are lean_parse_error; well-formed
    # Lean outside this subset (def/abbrev/axiom, instance binders,
    # let/match/fun/if, big operators, @[attributes], binder defaults) is
    # lean_unsupported.
    class LeanParser
      class Refusal < StandardError
        attr_reader :diagnostic

        def initialize(diagnostic)
          @diagnostic = diagnostic
          super(diagnostic.message)
        end
      end
      private_constant :Refusal

      SUPPORTED_DECLARATIONS = %w[theorem lemma example].freeze
      UNSUPPORTED_DECLARATIONS = %w[
        def abbrev axiom instance structure inductive class opaque
        noncomputable partial unsafe macro syntax notation elab
        macro_rules declare_syntax_cat initialize builtin_initialize
      ].freeze
      MODIFIERS = %w[private protected].freeze
      UNSUPPORTED_COMMANDS = %w[
        open namespace section variable universe set_option attribute
        export end
      ].freeze
      UNSUPPORTED_WORDS = %w[
        let match fun do have calc show where if then else by sorry admit
      ].freeze
      UNSUPPORTED_SYMBOLS = %w[∑ ∏ ∫ @ ⟨ ⟩].freeze
      BRACKET_PAIRS = {
        "(" => ")", "{" => "}", "[" => "]", "⦃" => "⦄", "⟨" => "⟩"
      }.freeze
      CLOSING_BRACKETS = BRACKET_PAIRS.values.freeze
      BINDER_BRACKETS = {
        "(" => :explicit, "{" => :implicit, "⦃" => :strict_implicit
      }.freeze
      NAME = /[\p{L}_][\p{L}\p{N}_'!?.]*/
      WORD = /[\p{L}_][\p{L}\p{N}_'!?]*/
      FULL_NAME = /\A#{NAME}\z/
      TRAILING_OPERATORS = %w[
        = → ↔ ∧ ∨ + - * / < > ≤ ≥ ≠ − , :
      ].freeze
      LEADING_OPERATORS = %w[= → ↔ ∧ ∨ * / < > ≤ ≥ ≠ ,].freeze

      def self.parse(text)
        new(text).parse
      end

      def initialize(text)
        @text = text
        @masked = nil
      end

      def parse
        return invalid_input unless valid_text?

        return empty_input if @text.strip.empty?

        @masked = mask_comments(@text)
        start = skip_imports(skip_space(0))
        return no_statement(start) if start >= @masked.length

        statement = parse_statement(start)
        check_structure(statement)
      rescue Refusal => e
        status = e.diagnostic.code == "lean_unsupported" ? :unsupported : :unparseable
        LeanParseResult.new(status: status, diagnostics: [e.diagnostic])
      rescue SystemStackError => e
        LeanParseResult.new(
          status: :unparseable,
          diagnostics: [Diagnostic.new(
            code: "depth_exceeded",
            message: "Lean statement nesting exceeded the recursion limit",
            cause: e,
          )],
        )
      rescue StandardError => e
        LeanParseResult.new(
          status: :unparseable,
          diagnostics: [Diagnostic.new(
            code: "internal_error",
            message: "internal error: #{e.class}: #{e.message}",
            cause: e,
          )],
        )
      end

      private

      def valid_text?
        @text.is_a?(String) && @text.valid_encoding? &&
          @text.encoding.ascii_compatible?
      end

      def invalid_input
        LeanParseResult.new(
          status: :unparseable,
          diagnostics: [Diagnostic.new(
            code: "invalid_input",
            message: "Lean statement must be a String with valid encoding",
          )],
        )
      end

      def empty_input
        LeanParseResult.new(
          status: :unparseable,
          diagnostics: [Diagnostic.new(code: "empty_input",
                                       message: "Lean statement is blank")],
        )
      end

      def no_statement(offset)
        refuse_parse("no Lean declaration or proposition found", offset)
      end

      def check_structure(statement)
        if statement.valid_structure?
          LeanParseResult.new(status: :parsed, statement: statement)
        else
          diagnostic = Diagnostic.new(
            code: "lean_unsupported",
            message: "Lean statement structure is outside the supported " \
                     "subset: #{statement.structure.issues.join(', ')}",
          )
          LeanParseResult.new(status: :unsupported, statement: statement,
                              diagnostics: [diagnostic])
        end
      end

      # Replace Lean comments and copy string literals verbatim, preserving
      # character offsets so diagnostics point into the original text.
      def mask_comments(text)
        chars = text.chars
        masked = chars.dup
        index = 0
        length = chars.length
        while index < length
          index = mask_comment_at(chars, masked, index, length)
        end
        masked.join
      end

      def mask_comment_at(chars, masked, index, length)
        if chars[index] == "-" && chars[index + 1] == "-"
          mask_line_comment(chars, masked, index, length)
        elsif chars[index] == "/" && chars[index + 1] == "-"
          mask_block_comment(chars, masked, index, length)
        elsif chars[index] == '"'
          skip_string(chars, index, length)
        else
          index + 1
        end
      end

      def mask_line_comment(chars, masked, index, length)
        while index < length && chars[index] != "\n"
          masked[index] = " "
          index += 1
        end
        index
      end

      def mask_block_comment(chars, masked, index, length)
        depth = 1
        masked[index] = " "
        masked[index + 1] = " "
        index += 2
        while index < length && depth.positive?
          depth, index = mask_block_inner(chars, masked, index, depth)
        end
        index
      end

      def mask_block_inner(chars, masked, index, depth)
        if chars[index] == "/" && chars[index + 1] == "-"
          masked[index] = " "
          masked[index + 1] = " "
          [depth + 1, index + 2]
        elsif chars[index] == "-" && chars[index + 1] == "/"
          masked[index] = " "
          masked[index + 1] = " "
          [depth - 1, index + 2]
        else
          masked[index] = " " unless chars[index] == "\n"
          [depth, index + 1]
        end
      end

      def skip_string(chars, index, length)
        index += 1
        while index < length && chars[index] != '"'
          index += chars[index] == "\\" ? 2 : 1
        end
        index + 1
      end

      def skip_space(position, stop = @masked.length)
        position += 1 while position < stop && @masked[position].match?(/\s/)
        position
      end

      def skip_imports(position)
        loop do
          position = skip_space(position)
          break unless @masked[position..]&.match?(/\Aimport\b/)

          newline = @masked.index("\n", position)
          position = newline ? newline + 1 : @masked.length
        end
        position
      end

      def parse_statement(start)
        if @masked[start] == "#"
          command = @masked[start..][/\A#\w+/]
          refuse_unsupported("Lean command `#{command}` is outside the supported subset", start)
        end
        if @masked[start] == "@" && @masked[start + 1] == "["
          refuse_unsupported("attribute syntax `@[...]` is outside the supported subset", start)
        end

        word, after_word = read_token(WORD, start)
        return parse_bare_proposition(start) if word.nil?

        return parse_modified_statement(start, word, after_word) if MODIFIERS.include?(word)
        return parse_declaration(word, after_word) if SUPPORTED_DECLARATIONS.include?(word)
        return unsupported_declaration(word, start) if declaration_or_command?(word)

        parse_bare_proposition(start)
      end

      def declaration_or_command?(word)
        UNSUPPORTED_DECLARATIONS.include?(word) ||
          UNSUPPORTED_COMMANDS.include?(word)
      end

      def unsupported_declaration(word, offset)
        refuse_unsupported(
          "Lean declaration `#{word}` is outside the supported statement " \
          "subset (theorem, lemma, example, or a bare proposition)",
          offset,
        )
      end

      def parse_modified_statement(start, modifier, after_modifier)
        inner_start = skip_space(after_modifier)
        inner_word, inner_after = read_token(WORD, inner_start)
        if inner_word.nil?
          refuse_parse("expected a declaration after `#{modifier}`", inner_start)
        end
        return unsupported_declaration(inner_word, inner_start) if declaration_or_command?(inner_word)

        unless SUPPORTED_DECLARATIONS.include?(inner_word)
          refuse_unsupported(
            "Lean modifier `#{modifier}` is outside the supported statement subset",
            start,
          )
        end
        parse_declaration(inner_word, inner_after)
      end

      def read_token(pattern, position)
        match = pattern.match(@masked, position)
        return [nil, position] unless match && match.begin(0) == position

        [match[0], match.end(0)]
      end

      def parse_declaration(word, position)
        kind = word.to_sym
        cursor = skip_space(position)
        name = nil
        unless kind == :example
          name, cursor = read_declaration_name(cursor)
          if name.nil?
            refuse_parse("expected a declaration name after `#{word}`", cursor)
          end
          cursor = skip_space(cursor)
        end

        binders, cursor = parse_binders(cursor)
        cursor = skip_space(cursor)
        refuse_parse("missing `:` before the conclusion", cursor) unless colon_at?(cursor)

        build_declaration(kind, name, binders, cursor)
      end

      def read_declaration_name(position)
        match = NAME.match(@masked, position)
        return [nil, position] unless match && match.begin(0) == position

        raw = match[0].sub(/\.+\z/, "")
        [raw, position + raw.length]
      end

      def colon_at?(position)
        @masked[position] == ":" && @masked[position + 1] != "="
      end

      def build_declaration(kind, name, binders, colon)
        conclusion_start = colon + 1
        conclusion_end, proof_start = find_conclusion_end(conclusion_start)
        conclusion = @text[conclusion_start...conclusion_end].strip
        refuse_parse("missing conclusion after `:`", colon) if conclusion.empty?
        if proof_start.nil?
          refuse_parse("missing `:=` proof after the conclusion", conclusion_end)
        end

        check_conclusion!(conclusion, conclusion_start)
        proof_style, proof_present = parse_proof(proof_start)
        LeanStatement.new(
          kind: kind, name: name, binders: binders,
          conclusion: conclusion, proof_style: proof_style,
          proof_present: proof_present, source: @text
        )
      end

      def parse_proof(proof_start)
        body = @masked[proof_start..].to_s.strip
        refuse_parse("missing proof body after `:=`", proof_start) if body.empty?

        style = body.match?(/\Aby\b/) ? "by" : "term"
        [style, true]
      end

      def find_conclusion_end(start)
        stack = []
        position = start
        while position < @masked.length
          char = @masked[position]
          if BRACKET_PAIRS.key?(char)
            stack << [char, position]
          elsif CLOSING_BRACKETS.include?(char)
            check_closing(stack, char, position)
          elsif stack.empty? && char == ":" && @masked[position + 1] == "="
            return [position, position + 2]
          end
          position += 1
        end
        check_unclosed(stack)
        [@masked.length, nil]
      end

      def check_closing(stack, char, position)
        opener = stack.pop
        return if opener && BRACKET_PAIRS[opener[0]] == char

        refuse_parse("mismatched bracket `#{char}`", position)
      end

      def check_unclosed(stack)
        return if stack.empty?

        opener, position = stack.last
        refuse_parse("unclosed bracket `#{opener}`", position)
      end

      def ensure_balanced(start, stop)
        stack = []
        position = start
        while position < stop
          char = @masked[position]
          if BRACKET_PAIRS.key?(char)
            stack << [char, position]
          elsif CLOSING_BRACKETS.include?(char)
            check_closing(stack, char, position)
          end
          position += 1
        end
        check_unclosed(stack)
      end

      def top_level_assignment(start, stop)
        stack = []
        position = start
        while position < stop
          char = @masked[position]
          if BRACKET_PAIRS.key?(char)
            stack << char
          elsif CLOSING_BRACKETS.include?(char)
            stack.pop
          elsif stack.empty? && char == ":" && @masked[position + 1] == "="
            return position
          end
          position += 1
        end
        nil
      end

      def parse_binders(position)
        binders = []
        loop do
          position = skip_space(position)
          char = @masked[position]
          break unless char == "[" || BINDER_BRACKETS.key?(char)

          if char == "["
            refuse_unsupported(
              "instance binder `[...]` is outside the supported binder subset",
              position,
            )
          end
          close_position = find_matching_bracket(position)
          binders << parse_binder_group(char, position, close_position)
          position = close_position + 1
        end
        [binders, position]
      end

      def find_matching_bracket(open_position)
        stack = []
        position = open_position
        while position < @masked.length
          char = @masked[position]
          if BRACKET_PAIRS.key?(char)
            stack << [char, position]
          elsif CLOSING_BRACKETS.include?(char)
            check_closing(stack, char, position)
            return position if stack.empty?
          end
          position += 1
        end
        check_unclosed(stack)
        open_position
      end

      def parse_binder_group(open_char, open_position, close_position)
        raw = @masked[(open_position + 1)...close_position]
        leading = raw[/\A\s*/].length
        content_start = open_position + 1 + leading
        content = raw.strip
        refuse_parse("empty binder group", open_position) if content.empty?
        refuse_binder_default(content, content_start)

        colon = binder_colon(content, content_start)
        if colon.nil?
          refuse_parse("binder group must be `names : type`", content_start)
        end

        content_end = content_start + content.length
        names_raw = @text[content_start...colon].strip
        type_raw = @text[(colon + 1)...content_end].strip
        names = parse_binder_names(names_raw, content_start)
        refuse_parse("missing binder type", colon + 1) if type_raw.empty?
        check_constructs!(type_raw, colon + 1)

        type_tokens = TokenNormalizer.normalize(type_raw, style: :lean)
        role = hypothesis_type?(type_tokens) ? :hypothesis : :variable
        LeanStatement::Binder.new(
          bracket: BINDER_BRACKETS.fetch(open_char), names: names,
          type: type_raw, type_tokens: type_tokens, role: role
        )
      end

      def refuse_binder_default(content, content_start)
        stack = []
        index = 0
        while index < content.length
          char = content[index]
          if BRACKET_PAIRS.key?(char)
            stack << char
          elsif CLOSING_BRACKETS.include?(char)
            stack.pop
          elsif stack.empty? && char == ":" && content[index + 1] == "="
            refuse_unsupported(
              "binder default value `:=` is outside the supported binder subset",
              content_start + index,
            )
          end
          index += 1
        end
      end

      def binder_colon(content, content_start)
        stack = []
        index = 0
        while index < content.length
          char = content[index]
          if BRACKET_PAIRS.key?(char)
            stack << char
          elsif CLOSING_BRACKETS.include?(char)
            stack.pop
          elsif stack.empty? && char == ":" && content[index + 1] == "="
            refuse_unsupported(
              "binder default value `:=` is outside the supported binder subset",
              content_start + index,
            )
          elsif stack.empty? && char == ":"
            return content_start + index
          end
          index += 1
        end
        nil
      end

      def parse_binder_names(names_raw, offset)
        names = names_raw.split(/\s+/).reject(&:empty?)
        if names.empty? || names.any? { |name| !FULL_NAME.match?(name) }
          refuse_parse("invalid binder name `#{names_raw}`", offset)
        end
        names
      end

      def hypothesis_type?(type_tokens)
        type_tokens.any? do |token|
          LeanStatement::PROPOSITION_TOKENS.include?(token)
        end
      end

      def parse_bare_proposition(start)
        ensure_balanced(start, @masked.length)
        assignment = top_level_assignment(start, @masked.length)
        if assignment
          refuse_parse("unexpected `:=` outside a declaration", assignment)
        end

        conclusion = @text[start..].strip
        if conclusion.empty?
          refuse_parse("no Lean declaration or proposition found", start)
        end
        check_conclusion!(conclusion, start)
        LeanStatement.new(kind: :proposition, conclusion: conclusion,
                          source: @text)
      end

      def check_conclusion!(conclusion, offset)
        check_constructs!(conclusion, offset)
        stripped = conclusion.strip
        if LEADING_OPERATORS.any? { |op| stripped.start_with?(op) }
          refuse_parse("conclusion starts with an operator", offset)
        end
        return unless TRAILING_OPERATORS.any? { |op| stripped.end_with?(op) }

        refuse_parse("conclusion ends with an operator",
                     offset + conclusion.length - 1)
      end

      def check_constructs!(text, offset)
        text.scan(WORD) do
          word = Regexp.last_match(0)
          next unless UNSUPPORTED_WORDS.include?(word)

          refuse_unsupported(
            "Lean construct `#{word}` is outside the supported statement subset",
            offset + Regexp.last_match.begin(0),
          )
        end
        UNSUPPORTED_SYMBOLS.each do |symbol|
          index = text.index(symbol)
          next if index.nil?

          refuse_unsupported(
            "Lean symbol `#{symbol}` is outside the supported statement subset",
            offset + index,
          )
        end
      end

      def refuse_parse(message, char_offset)
        raise Refusal.new(Diagnostic.new(
                            code: "lean_parse_error",
                            message: message,
                            char_offset: char_offset,
                            byte_offset: byte_offset_of(char_offset),
                          ))
      end

      def refuse_unsupported(message, char_offset)
        raise Refusal.new(Diagnostic.new(
                            code: "lean_unsupported",
                            message: message,
                            char_offset: char_offset,
                            byte_offset: byte_offset_of(char_offset),
                          ))
      end

      def byte_offset_of(char_offset)
        return nil if char_offset.nil? || !@text.is_a?(String)

        @text[0...char_offset].to_s.bytesize
      end
    end
  end
end
