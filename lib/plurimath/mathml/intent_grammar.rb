# frozen_string_literal: true

require "strscan"

module Plurimath
  class Mathml
    # Reads the MathML 4 intent attribute grammar (section 5.1):
    #
    #   intent             := self-property-list | expression
    #   self-property-list := property+ S
    #   expression         := S ( term property* ) S
    #   term               := concept-or-literal | number | reference | application
    #   concept-or-literal := NCName
    #   number             := '-'? \d+ ( '.' \d+ )?
    #   reference          := '$' NCName
    #   application        := expression '(' arguments? S ')'
    #   arguments          := expression ( ',' expression )*
    #   property           := S ':' NCName
    #   S                  := [ \t\n\r]*
    #
    # The reader keeps every intent value verbatim, whether or not it matches
    # this grammar; this parser is for consumers that need the structure
    # (concept lookup, speech adapters, Content MathML mapping). `parse`
    # returns a SelfPropertyList or an Expression, or nil when the value is
    # not in the grammar.
    #
    # For compatibility with the colon-prefixed concept applications emitted
    # by Plurimath's `intent: true` writer (`:sum($l,$h,$naryand)`,
    # `:derivative(1,$f,x)`), a term may also be written `:NCName`. MathML 4
    # reserves a leading `:` for properties; a bare `:name` value is read as
    # a self-property-list, as the grammar specifies.
    module IntentGrammar
      # An expression is a term with an optional list of properties.
      # Properties are stored without their leading colon, in source order.
      Expression = Struct.new(:term, :properties, keyword_init: true)

      # The head of an application is itself an Expression; `arguments` holds
      # one Expression per argument. `name` is set for every kind except
      # :application. Literals keep their leading underscore; references
      # store the name without the `$`.
      Term = Struct.new(:kind, :name, :head, :arguments, keyword_init: true)

      # A top-level property list such as ":function" or ":pause-long".
      SelfPropertyList = Struct.new(:properties, keyword_init: true)

      NCNAME = Plurimath.shareable(
        /[\p{L}_][\p{L}\p{M}\p{N}._-]*/,
      )
      NUMBER = Plurimath.shareable(/-?[0-9]+(?:\.[0-9]+)?/)
      PROPERTY = Plurimath.shareable(/:([\p{L}_][\p{L}\p{M}\p{N}._-]*)/)
      LEGACY_CONCEPT = Plurimath.shareable(
        /:([\p{L}_][\p{L}\p{M}\p{N}._-]*)/,
      )
      SPACE = Plurimath.shareable(/[ \t\n\r]*/)
      OPEN_PAREN = Plurimath.shareable(/\(/)
      CLOSE_PAREN = Plurimath.shareable(/\)/)
      COMMA = Plurimath.shareable(/,/)
      REFERENCE_SIGIL = Plurimath.shareable(/\$/)

      module_function

      def parse(text)
        return nil unless text.is_a?(String)

        scanner = StringScanner.new(text)
        result = parse_intent(scanner)
        return nil unless result

        skip_space(scanner)
        scanner.eos? ? result : nil
      end

      def parse_intent(scanner)
        skip_space(scanner)
        self_properties = parse_self_property_list(scanner)
        return self_properties if self_properties

        scanner.pos = 0
        parse_expression(scanner)
      end

      def parse_self_property_list(scanner)
        start = scanner.pos
        properties = parse_properties(scanner)
        skip_space(scanner)
        if properties.empty? || !scanner.eos?
          scanner.pos = start
          return nil
        end

        SelfPropertyList.new(properties: properties)
      end

      # expression := S ( term property* ) S
      # application := expression '(' arguments? S ')'
      #
      # A term followed by properties and '(' is an application whose head is
      # that expression; properties after the ')' belong to the outer
      # expression.
      def parse_expression(scanner)
        skip_space(scanner)
        term = parse_base_term(scanner)
        return nil unless term

        properties = parse_properties(scanner)
        loop do
          skip_space(scanner)
          break unless scanner.check(OPEN_PAREN)

          head = Expression.new(term: term, properties: properties)
          term = parse_application(scanner, head)
          return nil unless term

          properties = parse_properties(scanner)
        end
        Expression.new(term: term, properties: properties)
      end

      def parse_application(scanner, head)
        scanner.getch
        skip_space(scanner)
        arguments = parse_arguments(scanner)
        return nil unless arguments

        skip_space(scanner)
        return nil unless scanner.scan(CLOSE_PAREN)

        Term.new(kind: :application, head: head, arguments: arguments)
      end

      def parse_arguments(scanner)
        arguments = []
        return arguments if scanner.check(CLOSE_PAREN)

        loop do
          argument = parse_expression(scanner)
          return nil unless argument

          arguments << argument
          skip_space(scanner)
          break unless scanner.scan(COMMA)

          skip_space(scanner)
        end
        arguments
      end

      # term := concept-or-literal | number | reference | :NCName application
      # parse_base_term leaves the application's '(' to parse_expression.
      def parse_base_term(scanner)
        if (number = scanner.scan(NUMBER))
          return Term.new(kind: :number, name: number)
        end

        if scanner.scan(REFERENCE_SIGIL)
          name = scanner.scan(NCNAME)
          return name && Term.new(kind: :reference, name: name)
        end

        if (name = scanner.scan(NCNAME))
          kind = name.start_with?("_") ? :literal : :concept
          return Term.new(kind: kind, name: name)
        end

        legacy = scanner.scan(LEGACY_CONCEPT)
        return unless legacy

        name = scanner[1]
        return unless scanner.check(OPEN_PAREN)

        Term.new(kind: :concept, name: name)
      end

      # property := S ':' NCName
      def parse_properties(scanner)
        properties = []
        loop do
          start = scanner.pos
          skip_space(scanner)
          match = scanner.scan(PROPERTY)
          unless match
            scanner.pos = start
            break
          end

          properties << scanner[1]
        end
        properties
      end

      def skip_space(scanner)
        scanner.scan(SPACE)
      end
    end
  end
end
