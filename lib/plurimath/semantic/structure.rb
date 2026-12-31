# frozen_string_literal: true

module Plurimath
  module Semantic
    # Builds the structural canonical term of a Plurimath model node.
    #
    # Structural equivalence compares the model's content structure after
    # erasing non-semantic metadata: Formula source text and display flags,
    # symbol spacing/display options, function layout options, and MathML
    # `intent` annotations. No precedence parsing, token reordering or
    # grouping removal happens here.
    class Structure
      def call(formula)
        lower(formula)
      end

      def lower(node)
        return Term.unit(Units.raw_identity(node)) if ModelReader.unitsml_node?(node)

        case node
        when nil then Term.absent
        when ::Array then Term.sequence(node.map { |item| lower(item) })
        when String then Term.text(ModelReader.normalize_text(node))
        when Math::Formula then formula_term(node)
        when Math::Number then Term.number(ModelReader.number_literal(node))
        when Math::Symbols::Symbol then Term.symbol(ModelReader.symbol_glyph(node))
        when Math::Function::Intent, Math::Function::Arg then lower(node.parameter_one)
        when Math::Function::Text then Term.text(ModelReader.text_value(node))
        when Math::Function::Frac then frac_term(node)
        when Math::Function::Sum, Math::Function::Prod then sum_term(node)
        when Math::Function::Nary then nary_term(node)
        when Math::Function::Int, Math::Function::Oint then int_term(node)
        else generic_term(node)
        end
      end

      private

      # The MathML reader wraps an intent-annotated row in an extra Formula
      # to carry the annotation. The intent is metadata, so that wrapper is
      # erased together with the Intent node.
      def formula_term(node)
        values = Array(node.value)
        if values.length == 1 && ModelReader.intent_node?(values.first)
          return lower(values.first)
        end

        Term.sequence(values.map { |item| lower(item) })
      end

      def frac_term(node)
        head = choose?(node) ? "binom" : "frac"
        Term.call(head,
                  [lower(node.parameter_one), lower(node.parameter_two)],
                  roles: %i[numerator denominator])
      end

      def choose?(node)
        options = node.respond_to?(:options) ? node.options : nil
        options.is_a?(Hash) && options.key?(:choose)
      end

      def sum_term(node)
        Term.call(ModelReader.class_id(node.class),
                  [lower(node.parameter_one), lower(node.parameter_two),
                   lower(node.parameter_three)],
                  roles: %i[subscript superscript body])
      end

      def nary_term(node)
        Term.call("nary",
                  [lower(node.parameter_one), lower(node.parameter_two),
                   lower(node.parameter_three), lower(node.parameter_four)],
                  roles: %i[operator subscript superscript body])
      end

      def int_term(node)
        Term.call(ModelReader.class_id(node.class),
                  [lower(node.parameter_one), lower(node.parameter_two),
                   lower(node.parameter_three)],
                  roles: %i[lower upper integrand])
      end

      def generic_term(node)
        fields = ModelReader.fields(node)
        args = fields.map { |field| lower(node.public_send(field)) }
        Term.call(ModelReader.class_id(node.class), args,
                  roles: fields.map(&:to_sym))
      end
    end
  end
end
