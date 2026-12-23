# frozen_string_literal: true

module Plurimath
  module Formatter
    module Numbers
      # Per-render view of merged formatter symbols and resolved precision.
      class FormatOptions
        DEFAULT_EXPONENT_SEPARATOR = OptionSchema.fallback(:e)
        DEFAULT_DECIMAL = OptionSchema.fallback(:decimal)
        DEFAULT_FRACTION_PRECISION = 3
        DEFAULT_GROUP = OptionSchema.fallback(:group)
        DEFAULT_GROUP_DIGITS = OptionSchema.fallback(:group_digits)
        DEFAULT_PADDING = OptionSchema.fallback(:padding)
        DEFAULT_TIMES = OptionSchema.fallback(:times)

        attr_reader :exponent_separator, :exponent_sign, :notation, :symbols,
                    :precision, :times

        # The options that decide which digits a number renders with: the
        # digit budgets, the padding, the base and the notation. An exact
        # rendering (NumberFormatter#exact_number) applies none of them,
        # whichever layer they come from. Derived from the option schema.
        DIGIT_AFFECTING_KEYS = OptionSchema.digit_affecting_keys.freeze

        def initialize(
          source = nil,
          symbols: {},
          precision: nil,
          precision_resolver: nil
        )
          @symbols = symbols.dup
          validate_padding_options!
          @notation = symbol_option(:notation)
          @exponent_separator = symbol_option(:e) || DEFAULT_EXPONENT_SEPARATOR
          @times = symbol_option(:times) || DEFAULT_TIMES
          @precision = resolve_precision(source, precision, precision_resolver)
          @exponent_sign = symbol_option(:exponent_sign)
        end

        def base
          assert_type!(:base, :base)
          value = symbols[:base]
          return Base::DEFAULT_BASE if value.nil?

          # Numeric String/Symbol forms are normalized; anything else is left
          # raw so BaseNotation reports it through UnsupportedBase.
          coerce_integer(value) { return value }
        end

        def base_prefix
          separator_option(:base_prefix).to_s
        end

        def base_prefix?
          symbols.key?(:base_prefix)
        end

        def base_postfix
          separator_option(:base_postfix)
        end

        def base_postfix?
          symbols.key?(:base_postfix)
        end

        def decimal
          # An explicitly passed nil renders without a separator; output
          # correctness is then the caller's responsibility.
          separator_option(:decimal, default: DEFAULT_DECIMAL)
        end

        def digit_count
          integer_option(:digit_count, default: 0)
        end

        def fraction_group
          separator_option(:fraction_group).to_s
        end

        def fraction_group_digits
          integer_option(:fraction_group_digits)
        end

        def group
          # Unlike decimal, an explicit nil group falls back to the default
          # separator; use "" to disable grouping.
          (separator_option(:group,
                            default: DEFAULT_GROUP) || DEFAULT_GROUP).to_s
        end

        def group_digits
          integer_option(:group_digits, default: DEFAULT_GROUP_DIGITS)
        end

        # The hanging-digit rule: :isolate keeps a lone leading digit on its
        # own (1 234, the default); :fold merges it into the next group (1234,
        # BIPM SI Brochure §5.4.4). The accepted values and the default come
        # from the option schema.
        def hanging
          symbol_option(:hanging) || OptionSchema.fallback(:hanging)
        end

        # CLDR secondaryGroupingSize: the size of every group above the
        # primary one (the Indian 3-2-2 pattern, hi/en-IN); 0 = none.
        def secondary_group_digits
          integer_option(:secondary_group_digits, default: 0)
        end

        # CLDR minimumGroupingDigits: a number with fewer than this many
        # digits plus the primary size is not grouped at all (UTS #35); 1 is
        # the CLDR default.
        def minimum_grouping_digits
          integer_option(:minimum_grouping_digits, default: 1)
        end

        def hex_capital
          assert_type!(:hex_capital, :hex_capital)
          value = symbols[:hex_capital]
          return if value.nil?

          # Accept only Boolean/String/Symbol and reject any other type.
          # Attribute-parsing callers deliver String/Symbol (:true,
          # "numbers_only"), so the accepted forms normalize through to_s.
          case value
          when true, false, String, Symbol
            case value.to_s
            when "true" then true
            when "numbers_only" then :numbers_only
            end
          else
            invalid_option!(:hex_capital, value)
          end
        end

        def number_sign
          symbol_option(:number_sign)
        end

        def padding
          value = separator_option(:padding, default: DEFAULT_PADDING).to_s
          value.empty? ? DEFAULT_PADDING : value[0]
        end

        def padding_digits
          integer_option(:padding_digits, default: 0)
        end

        def padding_group_digits
          integer_option(:padding_group_digits, default: 0)
        end

        def notation_supported?
          NotationRenderer.supported?(notation)
        end

        # Whether precision came from the caller (kwarg or symbols) rather
        # than being inferred from the source by the resolver.
        def explicit_precision?
          @explicit_precision
        end

        def significant
          integer_option(:significant, default: 0)
        end

        # `significant` as applied to digits: integer padding fixes the digit
        # width, so padding takes precedence and disables significant rounding.
        def effective_significant
          value = significant
          integer_padding? ? 0 : value
        end

        def to_h
          symbols.dup
        end

        # The same options with every digit-affecting key removed: the
        # separators, the grouping rules and the signs only.
        def symbols_only
          self.class.new(symbols: symbols.except(*DIGIT_AFFECTING_KEYS))
        end

        private

        def resolve_precision(source, precision, precision_resolver)
          assert_type!(:precision, :integer)
          # A nil check (not ||) so that explicit false reaches validation.
          effective_precision = precision.nil? ? symbols[:precision] : precision
          unless effective_precision.nil?
            value = effective_precision
            effective_precision = coerce_integer(value) do
              invalid_option!(:precision, value)
            end
            if effective_precision.negative?
              invalid_option!(:precision, value,
                              expected: "a non-negative integer")
            end
          end
          @explicit_precision = !effective_precision.nil?
          return effective_precision unless precision_resolver

          precision_resolver.resolve(
            source,
            precision: effective_precision,
            base: base,
            significant: effective_significant,
            digit_count: digit_count,
            notation_supported: notation_supported?,
          )
        end

        # Counts must be non-negative Integers; numeric String/Symbol forms are
        # normalized because attribute-parsing callers deliver those.
        def integer_option(key, default: nil)
          assert_type!(key, :integer)
          value = symbols[key]
          return default if value.nil?

          integer = coerce_integer(value) { invalid_option!(key, value) }
          if integer.negative?
            invalid_option!(key, value,
                            expected: "a non-negative integer")
          end

          integer
        end

        def coerce_integer(value)
          case value
          when ::Integer then value
          when true, false, Float then yield
          else
            begin
              Integer(value.to_s, 10)
            rescue ArgumentError, TypeError
              yield
            end
          end
        end

        # Separators are free-form strings; explicit nil disables the
        # separator, and Booleans are always a caller bug.
        def separator_option(key, default: nil)
          assert_type!(key, :separator)
          value = symbols.fetch(key, default)
          invalid_option!(key, value) if [true, false].include?(value)

          value
        end

        def symbol_option(key)
          assert_type!(key, :symbol, :enum)
          value = symbols[key]
          return if value.nil?

          # Enumerated/symbol options accept only String or Symbol; reject
          # other types (and booleans) instead of coercing arbitrary input.
          unless value.is_a?(String) || value.is_a?(Symbol)
            invalid_option!(key,
                            value)
          end

          symbol = value.to_sym
          validate_enum!(key, symbol)
          symbol
        end

        # An `:enum` option is restricted to the schema's `values`; a
        # `:symbol` option accepts any String/Symbol (its `recognized` values
        # only select behaviour).
        def validate_enum!(key, value)
          return unless OptionSchema.type(key) == :enum

          values = OptionSchema.values(key)
          return if values.include?(value)

          invalid_option!(key, value, expected: "one of #{values.join(', ')}")
        end

        # The reader for an option must match its schema type: calling the
        # integer reader for a separator (or any other mix-up) is a bug in
        # this file, not a caller error.
        def assert_type!(key, *types)
          type = OptionSchema.type(key)
          return if types.include?(type)

          raise ArgumentError,
                "formatter option #{key.inspect} is a #{type}, not #{types.join('/')}"
        end

        def invalid_option!(key, value, expected: nil)
          raise Plurimath::ConfigurationError.new(
            :invalid_formatter_option,
            option: key,
            value: value,
            supported: expected,
          )
        end

        def integer_padding?
          padding_digits.positive? || padding_group_digits.positive?
        end

        # Both width options may be supplied when they state the same positive
        # width; differing widths remain a configuration conflict.
        def validate_padding_options!
          return unless symbols.key?(:padding_digits) && symbols.key?(:padding_group_digits)
          return if matching_padding_widths?

          raise Plurimath::ConfigurationError.new(
            :conflicting_formatter_options,
            supported: %i[padding_digits padding_group_digits],
          )
        end

        def matching_padding_widths?
          digits = coerce_integer(symbols[:padding_digits]) { return false }
          group = coerce_integer(symbols[:padding_group_digits]) { return false }

          digits.positive? && digits == group
        end
      end
    end
  end
end
