# frozen_string_literal: true

module Plurimath
  module Formatter
    class Standard < Plurimath::NumberFormatter
      DEFAULT_OPTIONS = {
        fraction_group_digits: 3,
        exponent_sign: nil,
        fraction_group: "'",
        number_sign: nil,
        notation: :basic,
        padding: "0",
        group_digits: 3,
        secondary_group_digits: 0,
        minimum_grouping_digits: 1,
        hanging: :isolate,
        significant: 0,
        digit_count: 0,
        precision: 0,
        decimal: ".",
        group: ",",
        times: "x",
        e: "e",
      }.freeze

      # `options[:authority]` selects the number authority the profile typesets
      # under (Formatter::Numbers::Authorities), and a String `options[:format]`
      # one of its named formats. The profile's own values are the `defaults:`
      # layer — above the locale config, below any authority, per formatter or
      # per call — and only what the caller stated sits above the authority.
      def initialize(
        locale: "en",
        string_format: nil,
        options: {},
        precision: nil
      )
        options = validated_options(options)
        super(
          locale,
          localize_number: string_format,
          symbols: options.except(:authority, :format),
          precision: precision,
          authority: options[:authority],
          format: options[:format],
          defaults: apply_default_symbols({}),
        )
      end

      def set_default_options(options)
        apply_default_symbols(validated_options(options))
      end

      private

      def validated_options(options)
        unless options.nil? || options.is_a?(Hash)
          raise Plurimath::ConfigurationError.new(
            :invalid_formatter_option, option: :options, value: options, supported: "a Hash"
          )
        end

        options ? options.dup : {}
      end

      def apply_default_symbols(options)
        %i[
          fraction_group_digits
          fraction_group
          exponent_sign
          group_digits
          secondary_group_digits
          minimum_grouping_digits
          hanging
          padding
          number_sign
          significant
          notation
          decimal
          group
          times
          e
        ].each { |key| default_key(options, key) }
        options
      end

      def default_key(options, key)
        options[key] = self.class::DEFAULT_OPTIONS[key] unless options.key?(key)
      end
    end
  end
end
