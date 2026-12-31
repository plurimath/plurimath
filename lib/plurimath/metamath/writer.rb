# frozen_string_literal: true

module Plurimath
  class Metamath
    # Writes a Metamath Theorem node back as a self-contained database
    # snippet ($c/$v/$f/$e/$d/$p, proof text opaque), or a Formula as a
    # Metamath token sequence using the common set.mm tokens.
    class Writer
      TOKENS = Plurimath.shareable({
        "Rightarrow" => "->", "To" => "->", "UpcaseRightarrow" => "->",
        "Leftrightarrow" => "<->", "Harr" => "<->", "Iff" => "<->",
        "Lnot" => "-.", "Neg" => "-.",
        "Land" => "/\\", "Wedge" => "/\\", "Lor" => "\\/", "Vee" => "\\/",
        "Aa" => "A.", "Forall" => "A.", "Exi" => "E.", "Ee" => "E.",
        "Exists" => "E.", "In" => "e.", "Equal" => "=", "Ne" => "=/=",
        "Neq" => "=/=", "Plus" => "+", "Minus" => "-", "Times" => "x.",
        "Cdot" => "x.", "Emptyset" => "(/)", "Vdash" => "|-"
      }.freeze)
      VARIABLES = Plurimath.shareable({
        "Phi" => "ph", "Psi" => "ps", "Chi" => "ch", "Theta" => "th",
        "Tau" => "ta", "Eta" => "et", "Zeta" => "ze", "Sigma" => "si",
        "Rho" => "rh", "Mu" => "mu", "Lambda" => "la", "Kappa" => "ka"
      }.freeze)
      PARENS = Plurimath.shareable({
        "Lround" => "(", "Rround" => ")", "Lcurly" => "{", "Rcurly" => "}",
        "Lsquare" => "[", "Rsquare" => "]", "Langle" => "<.",
        "Rangle" => ">."
      }.freeze)
      UNICODE_TOKENS = Plurimath.shareable({
        "φ" => "ph", "ψ" => "ps", "χ" => "ch", "θ" => "th", "τ" => "ta",
        "η" => "et", "ζ" => "ze", "σ" => "si", "ρ" => "rh", "μ" => "mu",
        "λ" => "la", "κ" => "ka", "→" => "->", "↔" => "<->",
        "¬" => "-.", "∧" => "/\\", "∨" => "\\/", "∀" => "A.",
        "∃" => "E.", "∈" => "e.", "⊆" => "C_", "⊂" => "C.",
        "∪" => "u.", "∩" => "i^i", "×" => "x.", "∅" => "(/)",
        "⊢" => "|-"
      }.freeze)

      def serialize(node, **)
        if node.is_a?(Theorem)
          scoped(database_snippet(node))
        elsif node.is_a?(Math::Formula) && node.value.any?(Theorem)
          node.value.grep(Theorem)
            .map { |theorem| scoped(database_snippet(theorem)) }.join("\n")
        else
          token_sequence(node).join(" ")
        end
      end

      private

      # Each theorem's declarations are scoped so several snippets can be
      # concatenated and reparsed without their hypotheses leaking.
      def scoped(snippet)
        "${\n#{snippet}\n$}"
      end

      def database_snippet(theorem)
        variables = floating_variables(theorem)
        constants = content_tokens(theorem).reject { |token| variables.include?(token) }.uniq
        lines = []
        lines << "$c #{constants.join(' ')} $." unless constants.empty?
        lines << "$v #{variables.join(' ')} $." unless variables.empty?
        theorem.hypotheses.each { |hypothesis| lines << hypothesis_line(hypothesis) }
        theorem.disjoint.each { |group| lines << "$d #{group} $." }
        lines << assertion_line(theorem)
        lines.join("\n")
      end

      def floating_variables(theorem)
        variables = theorem.hypotheses.select(&:floating?).filter_map(&:variable).uniq
        theorem.disjoint.each do |group|
          group.split.each do |variable|
            variables << variable unless variables.include?(variable)
          end
        end
        variables
      end

      def content_tokens(theorem)
        theorem.hypotheses.reject(&:floating?).flat_map(&:tokens) +
          theorem.tokens
      end

      def hypothesis_line(hypothesis)
        if hypothesis.floating?
          "$f #{hypothesis.typecode} #{hypothesis.variable} $."
        else
          "$e #{hypothesis.typecode} #{hypothesis.tokens.join(' ')} $."
        end
      end

      def assertion_line(theorem)
        tokens = theorem.tokens.join(" ")
        return "$a #{theorem.label} #{theorem.typecode} #{tokens} $." if theorem.kind == :axiom

        proof = theorem.proof.nil? ? "?" : theorem.proof
        "$p #{theorem.label} #{theorem.typecode} #{tokens} $= #{proof} $."
      end

      def token_sequence(node)
        case node
        when Math::Formula
          node.value.flat_map { |child| token_sequence(child) }
        when Math::Symbols::Symbol
          symbol_tokens(node)
        when Math::Function::Fenced
          fenced_tokens(node)
        when Math::Number
          [node.value.to_s]
        when Plurimath::Lean::Quantifier
          quantifier_tokens(node)
        else
          raise UnsupportedError.new(
            node.class.name,
            "no Metamath token spelling for #{node.class.name}",
          )
        end
      end

      def quantifier_tokens(node)
        token = { forall: "A.", exists: "E." }.fetch(node.kind, nil)
        raise UnsupportedError.new(node.kind.to_s, "no Metamath quantifier spelling") unless token

        names = node.binders.flat_map(&:names)
        [token, *names] + token_sequence(node.body)
      end

      def fenced_tokens(node)
        open = PARENS.fetch(short_name(node.parameter_one), "(")
        close = PARENS.fetch(short_name(node.parameter_three), ")")
        [open] + Array(node.parameter_two).flat_map { |item| token_sequence(item) } + [close]
      end

      def short_name(node)
        return nil unless node

        node.class.name.split("::").last
      end

      def symbol_tokens(node)
        name = node.class.name.split("::").last
        return [TOKENS.fetch(name)] if TOKENS.key?(name)
        return [VARIABLES.fetch(name)] if VARIABLES.key?(name)
        return [PARENS.fetch(name)] if PARENS.key?(name)

        glyph = glyph_text(node)
        return [UNICODE_TOKENS.fetch(glyph)] if UNICODE_TOKENS.key?(glyph)
        return [glyph] if glyph.match?(/\A[\p{L}\p{N}_]+(?:[.\^|_-][\p{L}\p{N}_]+)*\z/)

        raise UnsupportedError.new(
          glyph, "no Metamath token spelling for symbol #{glyph.inspect}"
        )
      end

      def glyph_text(node)
        if node.instance_of?(Math::Symbols::Symbol)
          return Utility.html_entity_to_unicode(node.value.to_s)
        end

        Utility.html_entity_to_unicode(node.to_unicodemath(options: {}).to_s)
      rescue StandardError
        Utility.html_entity_to_unicode(node.value.to_s)
      end
    end
  end
end
