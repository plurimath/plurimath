# frozen_string_literal: true

module Plurimath
  module Accessibility
    # Deterministic, local ClearSpeak-style speech generator. It walks the
    # shared Plurimath::Math model directly (no external engine) and renders
    # the core constructs with documented wording. See docs/accessibility.adoc
    # for the exact vocabulary and limits.
    class LocalSpeech < LocalRenderer
      private

      def number(value)
        value.to_s.gsub(".", " point ")
      end

      def identifier(token)
        Vocabulary.token_word(token)
      end

      def fraction(numerator, denominator)
        "StartFraction #{numerator} Over #{denominator} EndFraction"
      end

      def square_root(radicand)
        "StartRoot #{radicand} EndRoot"
      end

      def root(radicand, index)
        prefix = index.to_s.empty? ? "" : "RootIndex #{index} "
        "#{prefix}StartRoot #{radicand} EndRoot"
      end

      def power(base, exponent)
        return base.to_s if exponent.to_s.empty?

        "#{base} Superscript #{exponent}"
      end

      def subscript(base, script)
        return base.to_s if script.to_s.empty?

        "#{base} Subscript #{script}"
      end

      def subsup(base, sub, sup)
        parts = [base.to_s]
        parts << "Subscript #{sub}" unless sub.to_s.empty?
        parts << "Superscript #{sup}" unless sup.to_s.empty?
        parts.reject(&:empty?).join(" ")
      end

      def scripts(base, sub, sup)
        subsup(base, sub, sup)
      end

      def fence(open_word, body, close_word)
        [open_word, body, close_word].compact.reject(&:empty?).join(" ")
      end

      def delimiter_mark(word)
        word
      end

      def matrix_body(rows, open_word, close_word)
        width = rows.map(&:length).max || 0
        body = ["StartMatrix #{rows.length} by #{width}"]
        rows.each_with_index do |cells, index|
          body << "Row #{index + 1}: #{cells.join(', ')}"
        end
        body << "EndMatrix"
        [open_word, body.join(" "), close_word]
          .compact.reject(&:empty?).join(" ")
      end

      def function(name, argument)
        return name.to_s if argument.to_s.empty?

        "#{name} of #{argument}"
      end

      def binary_operation(name, left, right)
        [left, name, right].compact.reject(&:empty?).join(" ")
      end

      def nary(kind, lower, upper, operand)
        parts = [kind]
        parts << "from #{lower}" unless lower.to_s.empty?
        parts << "to #{upper}" unless upper.to_s.empty?
        parts << "of #{operand}" unless operand.to_s.empty?
        parts.join(" ")
      end

      def limit(sub, sup)
        parts = ["limit"]
        unless sub.to_s.empty?
          parts << "as #{sub.to_s.gsub(' arrow ', ' approaches ')}"
        end
        parts << "Superscript #{sup}" unless sup.to_s.empty?
        parts.join(" ")
      end

      def overset(base, script)
        return base.to_s if script.to_s.empty?

        "#{base} with #{script} above"
      end

      def underset(base, script)
        return base.to_s if script.to_s.empty?

        "#{base} with #{script} below"
      end

      def text(value)
        value.to_s
      end

      def linebreak
        "NewLine"
      end

      def uncertainty_rendered(phrase)
        phrase
      end

      def fallback_text(linear)
        linear
      end
    end
  end
end
