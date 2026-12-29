# frozen_string_literal: true

module Plurimath
  module Deprecation
    # Load the Precono emitter with this module: a worker Ractor calling
    # .warn cannot autoload it on Ruby < 3.4.
    Diagnostics

    BEHAVIORS = %i[collect raise silence].freeze
    DEFAULT_BEHAVIOR = :collect

    class << self
      def warn(feature:, message: nil, replacement: nil, since: nil,
remove_in: nil)
        feature = validate_feature(feature)
        return if behavior == :collect && emitted_features[feature]

        notice = build_notice(
          feature: feature,
          message: message,
          replacement: replacement,
          since: since,
          remove_in: remove_in,
        )

        case behavior
        when :silence
          nil
        when :raise
          raise notice
        when :collect
          emitted_features[feature] = notice
          emit_diagnostic(feature, notice)
        end
      end

      def behavior
        Plurimath.configuration.deprecation_behavior || DEFAULT_BEHAVIOR
      end

      def behavior=(behavior)
        Plurimath.configuration.deprecation_behavior = validate_behavior(behavior)
      end

      def notices
        emitted_features.values
      end

      # The Precono diagnostics recorded for the collected deprecation
      # notices on this Ractor.
      def diagnostics
        emitted_diagnostics.values
      end

      def clear!
        emitted_features.clear
        emitted_diagnostics.clear
      end

      private

      def emit_diagnostic(feature, notice)
        emitted_diagnostics[feature] = Diagnostics.diagnostic(
          code: "PLURIMATH_DEPRECATION",
          message: notice.to_s,
          metadata: { "plurimath.feature" => feature },
        )
        Diagnostics.log(
          "plurimath.deprecation",
          level: "warn",
          message: notice.to_s,
          attributes: { "plurimath.feature" => feature },
        )
      end

      def build_notice(feature:, message:, replacement:, since:, remove_in:)
        DeprecationError.new(
          feature: feature,
          message: message,
          replacement: replacement,
          since: since,
          remove_in: remove_in,
        )
      end

      # Per-Ractor state: notices and diagnostics collected on this Ractor's
      # Context runtime.
      def emitted_features
        deprecation_state[:notices]
      end

      def emitted_diagnostics
        deprecation_state[:diagnostics]
      end

      def deprecation_state
        Plurimath::Context.current.runtime.derived(self) do
          { notices: {}, diagnostics: {} }
        end
      end

      def validate_behavior(behavior)
        return behavior if BEHAVIORS.include?(behavior)

        raise ConfigurationError.new(
          :unsupported_deprecation_behavior,
          value: behavior,
          supported: BEHAVIORS,
        )
      end

      def validate_feature(feature)
        feature = feature.to_s
        return feature unless feature.empty?

        raise ConfigurationError.new(:missing_deprecation_feature)
      end
    end
  end
end
