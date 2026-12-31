# frozen_string_literal: true

module Plurimath
  module Math
    module Compile
      # Validates the closed options hash of one contract call and builds
      # the parse and output plans. An unknown key, a bad value, or an
      # option that does not apply to the notation pair is a structured
      # invalid_option or unsupported_option Refusal.
      module Options
        LIMIT_KEYS = %i[max_bytes max_depth max_nodes].freeze
        PARSE_KEYS = %i[locale version].freeze
        WRITE_KEYS = %i[
          display_style split_on_linebreak intent unary_function_spacing
          legacy_mstyle profile context
        ].freeze
        BASE_KEYS = (%i[strict] + LIMIT_KEYS).freeze
        VALIDATE_KEYS = (BASE_KEYS + PARSE_KEYS).freeze
        COMPILE_KEYS = (VALIDATE_KEYS + WRITE_KEYS).freeze
        BOOLEAN_KEYS = %i[
          strict display_style split_on_linebreak intent
          unary_function_spacing legacy_mstyle
        ].freeze
        MATHML_ONLY_KEYS = %i[intent unary_function_spacing legacy_mstyle].freeze
        MATH_TARGETS = %i[mathml omml].freeze
        BOOLEAN_VALUES = [true, false].freeze
        PRESENTATION_KEYS = %i[profile context].freeze
        PRESENTATION_TARGETS = %i[mathml omml].freeze
        PROFILES = %w[iso_80000_2].freeze
        CONTEXT_ROLES = %w[constant variable context_free_function].freeze
        CANONICAL_NOTATIONS = { pma: :asciimath }.freeze

        module_function

        # The notation normalize emits for +notation+. pma has no writer,
        # so its canonical form is AsciiMath, the notation it is a dialect of.
        def canonical_notation(notation)
          CANONICAL_NOTATIONS.fetch(notation, notation)
        end

        def resolve(raw, operation:, from:, to:)
          options = normalize_options(raw)
          validate_keys!(options, operation)
          validate_values!(options)
          validate_applicability!(options, from: from, to: to)
          build_plan(options, from: from, to: to)
        end

        def normalize_options(raw)
          raw = {} if raw.nil?
          unless raw.is_a?(Hash)
            refuse("invalid_option", "options must be a Hash")
          end

          raw.each_with_object({}) do |(key, value), normalized|
            unless key.is_a?(Symbol) || key.is_a?(String)
              refuse("invalid_option",
                     "option names must be strings or symbols")
            end
            normalized[key.to_sym] = value
          end
        end

        def validate_keys!(options, operation)
          allowed = operation == :compile ? COMPILE_KEYS : VALIDATE_KEYS
          unknown = options.keys - allowed
          return if unknown.empty?

          refuse("invalid_option",
                 "unknown option(s) for #{operation}: " \
                 "#{unknown.sort.map(&:inspect).join(', ')}; " \
                 "supported options: #{allowed.join(', ')}")
        end

        def validate_values!(options)
          validate_limits!(options)
          validate_booleans!(options)
          validate_locale!(options)
          validate_version!(options)
          validate_presentation!(options)
        end

        def validate_limits!(options)
          LIMIT_KEYS.each do |key|
            next unless options.key?(key)

            value = options[key]
            next if value.is_a?(Integer) && value.positive?

            refuse("invalid_option", "#{key} must be a positive integer")
          end
        end

        def validate_booleans!(options)
          BOOLEAN_KEYS.each do |key|
            next unless options.key?(key)

            next if BOOLEAN_VALUES.include?(options[key])

            refuse("invalid_option", "#{key} must be true or false")
          end
        end

        def validate_locale!(options)
          return unless options.key?(:locale)

          value = options[:locale]
          return if (value.is_a?(String) || value.is_a?(Symbol)) &&
            !value.to_s.empty?

          refuse("invalid_option",
                 "locale must be a non-empty string or symbol")
        end

        def validate_version!(options)
          return unless options.key?(:version)

          value = options[:version]
          return if value.is_a?(Integer) && [2, 3].include?(value)

          refuse("invalid_option", "version must be the integer 2 or 3")
        end

        def validate_presentation!(options)
          if options.key?(:profile)
            options[:profile] = normalize_profile(options[:profile])
          end
          return unless options.key?(:context)

          context = options[:context]
          refuse("invalid_option", "context must be a Hash") unless context.is_a?(Hash)
          normalized = normalize_context(context)
          if !normalized.empty? && !options.key?(:profile)
            refuse("invalid_option", "context requires profile")
          end
          options[:context] = normalized
        end

        def normalize_profile(value)
          profile = value.is_a?(String) ? value.to_sym : value
          return profile if profile.is_a?(Symbol) && PROFILES.include?(profile.to_s)

          PresentationProfile.resolve(profile)
          profile
        rescue ArgumentError => e
          refuse("invalid_option", e.message)
        end

        def normalize_context(context)
          context.each_with_object({}) do |(name, role), normalized|
            unless name.is_a?(String) || name.is_a?(Symbol)
              refuse("invalid_option", "context names must be strings or symbols")
            end
            normalized[name] = normalize_role(role)
          end
        end

        def normalize_role(role)
          unless role.is_a?(String) || role.is_a?(Symbol)
            refuse("invalid_option", unknown_role_message(role))
          end

          symbol = role.to_sym
          if CONTEXT_ROLES.include?(symbol.to_s)
            symbol
          else
            refuse("invalid_option", unknown_role_message(role))
          end
        end

        def unknown_role_message(role)
          "unknown context role #{role.inspect}; valid roles: " \
            "#{CONTEXT_ROLES.join(', ')}"
        end

        def validate_applicability!(options, from:, to:)
          validate_locale_applicability!(options, from)
          validate_version_applicability!(options, from, to)
          validate_write_applicability!(options, to)
        end

        def validate_locale_applicability!(options, from)
          return unless options.key?(:locale)
          return if Math::LOCALIZED_PARSE_TYPES.include?(from)

          refuse("unsupported_option",
                 "locale is not supported for #{from} input; supported " \
                 "input notations: #{Math::LOCALIZED_PARSE_TYPES.join(', ')}")
        end

        def validate_version_applicability!(options, from, to)
          return unless options.key?(:version)
          return if Math::VERSIONED_PARSE_TYPES.include?(from)
          return if to && Math::VERSIONED_PARSE_TYPES.include?(to)

          refuse("unsupported_option",
                 "version is only supported for " \
                 "#{Math::VERSIONED_PARSE_TYPES.join(' and ')} notations")
        end

        def validate_write_applicability!(options, to)
          options.each_key do |key|
            next unless WRITE_KEYS.include?(key)

            validate_write_key!(key, to)
          end
        end

        def validate_write_key!(key, to)
          targets = write_targets(key)
          return if targets.include?(to)

          refuse("unsupported_option",
                 "#{key} is only supported when to is #{targets.join(' or ')}")
        end

        def write_targets(key)
          return [:mathml] if MATHML_ONLY_KEYS.include?(key)
          return PRESENTATION_TARGETS if PRESENTATION_KEYS.include?(key)

          MATH_TARGETS
        end

        def build_plan(options, from:, to:)
          {
            max_bytes: options.fetch(:max_bytes, DEFAULT_MAX_BYTES),
            max_depth: options.fetch(:max_depth, DEFAULT_MAX_DEPTH),
            max_nodes: options.fetch(:max_nodes, DEFAULT_MAX_NODES),
            strict: options.fetch(:strict, true),
            parse: parse_plan(options, from),
            write: write_plan(options, to),
          }
        end

        def parse_plan(options, from)
          plan = {}
          plan[:locale] = options[:locale] if options.key?(:locale)
          plan[:version] = options[:version] if version_for?(options, from)
          plan
        end

        def write_plan(options, to)
          return {} unless to

          plan = {}
          plan[:version] = options[:version] if version_for?(options, to)
          WRITE_KEYS.each do |key|
            plan[key] = options[key] if options.key?(key)
          end
          plan
        end

        def version_for?(options, notation)
          options.key?(:version) &&
            Math::VERSIONED_PARSE_TYPES.include?(notation)
        end

        def refuse(code, message, **fields)
          raise Refusal.new(
            Diagnostic.new(code: code, message: message, **fields),
          )
        end
      end
    end
  end
end
