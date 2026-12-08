# frozen_string_literal: true

module Plurimath
  module Formatter
    module Numbers
      # Renders a number's digits as given, with the locale's symbols only:
      # the grouping separators, the decimal marker and the sign
      # (NumberFormatter#exact_number). The options arrive without any
      # digit-affecting key (FormatOptions#symbols_only), so only the
      # grouping stages run: nothing truncates, rounds, pads, re-bases or
      # re-notations the text.
      class ExactRenderer
        EXPONENT_PATTERN = /[eE][+-]?\d+\z/

        def initialize(source, options)
          if options.decimal.nil?
            raise Plurimath::ConfigurationError.new(
              :invalid_formatter_option,
              option: :decimal,
              value: nil,
              supported: "a String; without its decimal marker the number reads as another number",
            )
          end

          @source = source
          @options = options
          @integer_format = Integer.new(options)
          @fraction_format = Fraction.new(options)
        end

        def render
          "#{number}#{source.raw[EXPONENT_PATTERN]}"
        end

        private

        attr_reader :source, :options, :integer_format, :fraction_format

        def number
          FormattedNumber.new(
            sign: source.sign,
            integer_part: integer_format.format_groups(source.integer_digits),
            fraction_part: source.fraction_digits.empty? ? "" : fraction_format.format_groups(source.fraction_digits),
            decimal_separator: fraction_format.decimal,
            base_notation: base_notation,
            number_sign: options.number_sign,
          )
        end

        def base_notation
          @base_notation ||= BaseNotation.new(base: Base::DEFAULT_BASE)
        end
      end
    end
  end
end
