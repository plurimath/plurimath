# frozen_string_literal: true

module Plurimath
  module Formatter
    # The one machine-readable schema of the number-formatter options
    # (plurimath#747): every option the format pipeline reads, with its
    # type, the standard profile's default, its FormatOptions fallback, the
    # accepted values, a description and whether it is digit-affecting.
    #
    # Everything else derives from this table:
    # - Formatter::Standard::DEFAULT_OPTIONS (the `default` values) and the
    #   standard profile's defaults layer (`defaults_layer` keys);
    # - FormatOptions' validation (the `type`), its enum values and its
    #   DEFAULT_* fallbacks (`fallback`);
    # - FormatOptions::DIGIT_AFFECTING_KEYS (`digit_affecting`);
    # - the testsuite export's `option_schema` section, which the TypeScript,
    #   Rust and Python engines mirror, and the website's options reference.
    #
    # Types, and the validation FormatOptions applies to each:
    #   :separator    Free-form text, or nil; Booleans are refused.
    #   :integer      A non-negative Integer; numeric String/Symbol forms are
    #                 normalized, Boolean, Float and junk are refused.
    #   :symbol       A String or Symbol normalized to a Symbol; other types
    #                 are refused. `recognized` lists the values that select
    #                 behaviour (other symbols are accepted and act as the
    #                 default).
    #   :enum         A String or Symbol restricted to `values`.
    #   :base         An Integer base; numeric String/Symbol forms are
    #                 normalized, unsupported bases are refused by
    #                 BaseNotation.
    #   :hex_capital  true, "numbers_only" (String/Symbol accepted) or off
    #                 (false/nil); other types are refused.
    module OptionSchema
      # Deep-frozen so every Ractor can read the schema table.
      OPTIONS = Plurimath.shareable(
        {
          fraction_group_digits: {
            type: :integer, default: 3, fallback: nil, defaults_layer: true,
            digit_affecting: false,
            description: "Digits per fraction group"
          },
          exponent_sign: {
            type: :symbol, default: nil, fallback: nil, defaults_layer: true,
            digit_affecting: false,
            description: ":plus marks positive exponents"
          },
          fraction_group: {
            type: :separator, default: "'", fallback: nil, defaults_layer: true,
            digit_affecting: false,
            description: "Fraction grouping delimiter"
          },
          number_sign: {
            type: :symbol, default: nil, fallback: nil, defaults_layer: true,
            digit_affecting: false,
            description: ":plus adds a leading + to positive numbers"
          },
          notation: {
            type: :symbol, default: :basic, fallback: nil, defaults_layer: true,
            recognized: %i[basic e scientific engineering],
            digit_affecting: true,
            description: ":basic, :e, :scientific, or :engineering; the last " \
                         "three switch the notation renderer, anything else " \
                         "renders the localized number"
          },
          padding: {
            type: :separator, default: "0", fallback: "0", defaults_layer: true,
            digit_affecting: true,
            description: "Pad the integer part (the first character of the " \
                         "string is used)"
          },
          group_digits: {
            type: :integer, default: 3, fallback: 3, defaults_layer: true,
            digit_affecting: false,
            description: "Digits per integer group"
          },
          secondary_group_digits: {
            type: :integer, default: 0, fallback: 0, defaults_layer: true,
            digit_affecting: false,
            description: "Width of every group above the least significant " \
                         "(CLDR 3-2-2, e.g. en-IN)"
          },
          minimum_grouping_digits: {
            type: :integer, default: 1, fallback: 1, defaults_layer: true,
            digit_affecting: false,
            description: "Leave shorter numbers ungrouped (CLDR)"
          },
          hanging: {
            type: :enum, values: %i[isolate fold], default: :isolate,
            fallback: :isolate, defaults_layer: true,
            digit_affecting: false,
            description: "Keep a lone leading group (1 234) or fold it " \
                         "(1234, BIPM SI Brochure)"
          },
          significant: {
            type: :integer, default: 0, fallback: 0, defaults_layer: true,
            digit_affecting: true,
            description: "Significant digits to show; rounded"
          },
          digit_count: {
            type: :integer, default: 0, fallback: 0, defaults_layer: false,
            digit_affecting: true,
            description: "Total digits (integer and fraction)"
          },
          precision: {
            type: :integer, default: 0, fallback: nil, defaults_layer: false,
            digit_affecting: true,
            description: "Decimal places kept; truncated, not rounded"
          },
          decimal: {
            type: :separator, default: ".", fallback: ".", defaults_layer: true,
            digit_affecting: false,
            description: "Decimal point symbol"
          },
          group: {
            type: :separator, default: ",", fallback: ",", defaults_layer: true,
            digit_affecting: false,
            description: "Integer grouping delimiter"
          },
          times: {
            type: :symbol, default: "x", fallback: "\u{d7}",
            defaults_layer: true, digit_affecting: false,
            description: "Multiplication symbol for scientific and engineering " \
                         "notation"
          },
          e: {
            type: :symbol, default: "e", fallback: :e, defaults_layer: true,
            digit_affecting: false,
            description: "Exponent symbol for :e notation"
          },
          base: {
            type: :base, fallback: 10, defaults_layer: false, digit_affecting: true,
            description: "Numeric base: 2, 8, 10, or 16"
          },
          base_prefix: {
            type: :separator, fallback: nil, defaults_layer: false,
            digit_affecting: true,
            description: "Prefix for non-decimal bases (0b, 0o, 0x by default)"
          },
          base_postfix: {
            type: :separator, fallback: nil, defaults_layer: false,
            digit_affecting: true,
            description: "Postfix for non-decimal bases"
          },
          padding_digits: {
            type: :integer, fallback: 0, defaults_layer: false,
            digit_affecting: true,
            description: "Pad the integer part to this many digits"
          },
          padding_group_digits: {
            type: :integer, fallback: 0, defaults_layer: false,
            digit_affecting: true,
            description: "Pad the integer part to this many grouped digits " \
                         "(cannot be combined with padding_digits)"
          },
          hex_capital: {
            type: :hex_capital, fallback: nil, defaults_layer: false,
            digit_affecting: true,
            description: "Uppercase hexadecimal digits (true, :numbers_only)"
          },
        }.freeze,
      )

      module_function

      def fetch(key)
        OPTIONS.fetch(key)
      end

      def type(key)
        fetch(key).fetch(:type)
      end

      def values(key)
        fetch(key).fetch(:values)
      end

      def fallback(key)
        fetch(key)[:fallback]
      end

      # Formatter::Standard::DEFAULT_OPTIONS: the vocabulary with the
      # standard profile's own values, in schema order.
      def default_options
        OPTIONS.each_with_object({}) do |(name, spec), out|
          out[name] = spec[:default] if spec.key?(:default)
        end
      end

      # The keys Formatter::Standard applies as its defaults layer
      # (above the locale config, below any authority).
      def defaults_layer_keys
        OPTIONS.select { |_, spec| spec[:defaults_layer] }.keys
      end

      def digit_affecting_keys
        OPTIONS.select { |_, spec| spec[:digit_affecting] }.keys
      end

      # The export's `option_schema` section: strings and nulls only, the
      # keys in schema order.
      def export
        OPTIONS.to_h do |name, spec|
          [name.to_s, export_descriptor(spec)]
        end
      end

      def export_descriptor(spec)
        out = { "type" => spec[:type].to_s }
        out["default"] = export_value(spec[:default]) if spec.key?(:default)
        out["fallback"] = export_value(spec[:fallback])
        out["defaults_layer"] = spec[:defaults_layer]
        out["values"] = spec[:values].map(&:to_s) if spec.key?(:values)
        out["recognized"] = spec[:recognized].map(&:to_s) if spec.key?(:recognized)
        out["digit_affecting"] = spec[:digit_affecting]
        out["description"] = spec[:description]
        out
      end

      def export_value(value)
        value.is_a?(Symbol) ? value.to_s : value
      end
    end
  end
end
