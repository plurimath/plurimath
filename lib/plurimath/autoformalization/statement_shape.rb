# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # The common connective structure extracted from a normalized token
    # stream: quantifier binders, implication antecedents ("assumptions")
    # and top-level conjuncts of the conclusion ("claims"). The same shape
    # is built from an informal normalized formula and from a parsed Lean
    # statement, so both sides can be compared structurally.
    #
    # Extraction is syntactic:
    # * a leading ∀/∃ quantifier binds the tokens up to the next top-level
    #   comma; the binder segment is +names : type+, +names ∈ domain+ or
    #   bare names;
    # * top-level → splits an implication chain into antecedents and the
    #   conclusion;
    # * top-level ∧ splits the conclusion into its claims.
    #
    # +issues+ names shapes that fall outside these rules (empty claim,
    # unsupported binder segment); a shape with issues is not valid for
    # alignment.
    class StatementShape
      QUANTIFIERS = { "∀" => :forall, "∃" => :exists }.freeze
      BINDER_SEPARATORS = %w[: ∈].freeze
      OPENING = ["(", "[", "{"].freeze
      CLOSING = [")", "]", "}"].freeze
      BINDER_PUNCTUATION = ["(", ")", "[", "]", "{", "}", ","].freeze

      # One quantifier binder group: +kind+ is :forall or :exists, +names+
      # the bound identifiers, +type_tokens+ the normalized type or domain
      # tokens (empty when the binder carries none).
      class Binder
        attr_reader :kind, :names, :type_tokens

        def initialize(kind:, names:, type_tokens:)
          @kind = kind
          @names = Array(names).freeze
          @type_tokens = Array(type_tokens).freeze
          freeze
        end

        def to_h
          {
            "kind" => kind.to_s,
            "names" => names,
            "type_tokens" => type_tokens,
          }
        end
      end

      attr_reader :binders, :assumptions, :claims, :issues

      def self.from_tokens(tokens)
        new(Array(tokens))
      end

      def self.combine(binders:, assumptions:, claims:, issues: [])
        new([], binders: binders, assumptions: assumptions, claims: claims,
                issues: issues)
      end

      # With +tokens+, extracts the shape from a normalized token stream.
      # With explicit +binders+ / +assumptions+ / +claims+, builds the shape
      # directly (used to combine a Lean declaration's binders with its
      # conclusion shape).
      def initialize(tokens, binders: nil, assumptions: nil, claims: nil,
                     issues: nil)
        if binders || assumptions || claims
          @binders = Array(binders).freeze
          @assumptions = Array(assumptions).freeze
          @claims = Array(claims).freeze
          @issues = Array(issues).uniq.freeze
          freeze
          return
        end

        binders, rest, quantifier_issues = extract_quantifiers(tokens)
        assumptions, conclusion, implication_issues = split_implication(rest)
        claims = self.class.split_top_level(conclusion, "∧").map do |part|
          self.class.strip_outer_parens(part)
        end
        @binders = binders.freeze
        @assumptions = assumptions.freeze
        @claims = claims.freeze
        @issues = (quantifier_issues + implication_issues +
          claim_issues(claims) + assumption_issues(assumptions)).uniq.freeze
        freeze
      end

      def valid?
        issues.empty?
      end

      # Tokens of the proposition content: every assumption atom followed by
      # every claim atom. Quantifier declarations and binder roles are
      # excluded; hypothesis binder types are included on the Lean side as
      # assumptions.
      def proposition_tokens
        assumptions.flatten + claims.flatten
      end

      # The quantifier kinds, one entry per bound name (so a binder group
      # over two names counts twice, as in ∀ a b).
      def quantifier_kinds
        binders.flat_map do |binder|
          names = binder.names.empty? ? [nil] : binder.names
          names.map { binder.kind.to_s }
        end
      end

      # One [kind, name, type_tokens] entry per bound name, the unit of
      # binder comparison between informal and Lean statements.
      def binder_triples
        binders.flat_map do |binder|
          names = binder.names.empty? ? [nil] : binder.names
          names.map { |name| [binder.kind.to_s, name, binder.type_tokens] }
        end
      end

      # The set of top-level relation tokens of every claim (or "atom" when
      # a claim has none), used to decide whether the two sides share a
      # connective structure the shadow checks can compare.
      def claim_signatures
        claims.map { |claim| self.class.top_level_relation(claim) }
      end

      def assumption_signatures
        assumptions.map { |atom| self.class.top_level_relation(atom) }
      end

      def to_h
        {
          "quantifier_kinds" => quantifier_kinds,
          "binders" => binders.map(&:to_h),
          "assumptions" => assumptions.map { |atom| self.class.format(atom) },
          "claims" => claims.map { |claim| self.class.format(claim) },
          "issues" => issues,
        }
      end

      class << self
        def strip_outer_parens(tokens)
          result = tokens
          while result.first == "(" && result.last == ")" &&
              wraps_whole?(result)
            result = result[1...-1]
          end
          result
        end

        def wraps_whole?(tokens)
          depth = 0
          tokens.each_with_index do |token, index|
            depth += 1 if StatementShape::OPENING.include?(token)
            if StatementShape::CLOSING.include?(token)
              depth -= 1
              return false if depth.zero? && index < tokens.length - 1
            end
          end
          depth.zero?
        end

        def split_top_level(tokens, separator)
          parts = [[]]
          depth = 0
          tokens.each do |token|
            depth += 1 if StatementShape::OPENING.include?(token)
            depth -= 1 if StatementShape::CLOSING.include?(token) && depth.positive?
            if depth.zero? && token == separator
              parts << []
            else
              parts.last << token
            end
          end
          parts
        end

        # The first relation token at parenthesis depth zero, or "atom".
        def top_level_relation(tokens)
          depth = 0
          tokens.each do |token|
            depth += 1 if StatementShape::OPENING.include?(token)
            depth -= 1 if StatementShape::CLOSING.include?(token) && depth.positive?
            next unless depth.zero?
            return token if TokenNormalizer::RELATION_OPS.include?(token)
          end
          "atom"
        end

        def format(tokens)
          tokens.join(" ")
        end
      end

      private

      def extract_quantifiers(tokens)
        binders = []
        issues = []
        rest = tokens
        while QUANTIFIERS.key?(rest.first)
          kind = QUANTIFIERS.fetch(rest.first)
          segment, rest = split_binder_end(rest.drop(1))
          binder = parse_binder(kind, segment, issues)
          binders << binder if binder
        end
        [binders, rest, issues]
      end

      # Splits the binder segment from the conclusion: the binder ends at the
      # first top-level comma after a top-level binding separator (`:` or
      # `∈`), or at the first top-level comma when the binder has no
      # separator. Commas before the separator separate binder names, as in
      # ∀ a , b ∈ ℝ , P.
      def split_binder_end(tokens)
        separator = top_level_token_index(tokens) do |token|
          BINDER_SEPARATORS.include?(token)
        end
        from = separator ? separator + 1 : 0
        comma = top_level_token_index(tokens, from: from) { |token| token == "," }
        return [tokens, []] if comma.nil?

        [tokens[0...comma], tokens[(comma + 1)..]]
      end

      def top_level_token_index(tokens, from: 0)
        depth = 0
        tokens.each_with_index do |token, index|
          depth += 1 if OPENING.include?(token)
          depth -= 1 if CLOSING.include?(token) && depth.positive?
          next if index < from
          next unless depth.zero?
          return index if yield(token)
        end
        nil
      end

      def parse_binder(kind, segment, issues)
        segment = self.class.strip_outer_parens(segment)
        if segment.empty?
          issues << "empty_binder"
          return nil
        end

        separator_index = top_level_separator_index(segment)
        if separator_index
          parse_typed_binder(kind, segment, separator_index, issues)
        else
          parse_bare_binder(kind, segment, issues)
        end
      end

      def top_level_separator_index(tokens)
        depth = 0
        tokens.each_with_index do |token, index|
          depth += 1 if OPENING.include?(token)
          depth -= 1 if CLOSING.include?(token) && depth.positive?
          return index if depth.zero? && BINDER_SEPARATORS.include?(token)
        end
        nil
      end

      def parse_typed_binder(kind, segment, separator_index, issues)
        names_part = segment[0...separator_index]
        type_part = segment[(separator_index + 1)..]
        names = names_part.select { |token| identifier?(token) }
        leftovers = names_part.reject do |token|
          identifier?(token) || BINDER_PUNCTUATION.include?(token)
        end
        issues << "unsupported_binder" unless leftovers.empty?
        issues << "binder_without_name" if names.empty?
        type_tokens = self.class.strip_outer_parens(type_part)
        issues << "binder_without_type" if type_tokens.empty?
        Binder.new(kind: kind, names: names, type_tokens: type_tokens)
      end

      def parse_bare_binder(kind, segment, issues)
        names = segment.select { |token| identifier?(token) }
        leftovers = segment.reject do |token|
          identifier?(token) || BINDER_PUNCTUATION.include?(token)
        end
        issues << "unsupported_binder" unless leftovers.empty?
        issues << "binder_without_name" if names.empty?
        Binder.new(kind: kind, names: names, type_tokens: [])
      end

      def identifier?(token)
        TokenNormalizer.identifier_token?(token)
      end

      def split_implication(tokens)
        segments = self.class.split_top_level(tokens, "→")
        return [[], tokens, []] if segments.length <= 1

        assumptions = segments[0...-1].map do |part|
          self.class.strip_outer_parens(part)
        end
        [assumptions, segments.last, []]
      end

      def claim_issues(claims)
        issues = []
        issues << "empty_claim" if claims.empty? || claims.any?(&:empty?)
        issues
      end

      def assumption_issues(assumptions)
        assumptions.any?(&:empty?) ? ["empty_assumption"] : []
      end
    end
  end
end
