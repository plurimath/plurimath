# frozen_string_literal: true

module Plurimath
  class Configuration
    DEFAULT_DECIMAL = "."

    # Cap on bounded sum/prod iterations, guarding the untrusted-document
    # evaluation path against runaway loops. Set to nil to disable the cap.
    DEFAULT_MAX_ITERATIONS = 100_000

    # Entries in the per-Ractor AsciiMath parsed-document cache (see
    # Asciimath::ParseCache). 0 disables the cache.
    DEFAULT_ASCIIMATH_CACHE_SIZE = 256

    # The amath engine AsciiMath parsing runs. The default is the Ruby
    # engine, whose refusal positions the testsuite corpus records; :native
    # and :auto select the native tier (slower today, see docs/asciimath.adoc).
    DEFAULT_ASCIIMATH_ENGINE = :ruby
    ASCIIMATH_ENGINES = %i[ruby native auto].freeze

    # deprecation_behavior: nil keeps Deprecation's own default, so loading
    # the configuration does not load Deprecation.
    attr_reader :number_formatter, :locale, :evaluation_max_iterations,
                :deprecation_behavior, :asciimath_cache_size,
                :asciimath_engine

    def initialize(locale: nil, number_formatter: nil,
                   evaluation_max_iterations: DEFAULT_MAX_ITERATIONS,
                   deprecation_behavior: nil,
                   asciimath_cache_size: DEFAULT_ASCIIMATH_CACHE_SIZE,
                   asciimath_engine: DEFAULT_ASCIIMATH_ENGINE)
      @locale = locale
      @number_formatter = number_formatter
      @evaluation_max_iterations = evaluation_max_iterations
      @deprecation_behavior = deprecation_behavior
      @asciimath_cache_size = validate_asciimath_cache_size(asciimath_cache_size)
      @asciimath_engine = validate_asciimath_engine(asciimath_engine)
    end

    def self.from_snapshot(snapshot)
      snapshot ||= {}
      new(
        locale: snapshot[:locale],
        number_formatter: snapshot[:number_formatter],
        evaluation_max_iterations: snapshot.fetch(
          :evaluation_max_iterations, DEFAULT_MAX_ITERATIONS
        ),
        deprecation_behavior: snapshot[:deprecation_behavior],
        asciimath_cache_size: snapshot.fetch(
          :asciimath_cache_size, DEFAULT_ASCIIMATH_CACHE_SIZE
        ),
        asciimath_engine: snapshot[:asciimath_engine] || DEFAULT_ASCIIMATH_ENGINE,
      )
    end

    def number_formatter=(value)
      @number_formatter = value
      notify_change
    end

    def locale=(value)
      @locale = value
      notify_change
    end

    def evaluation_max_iterations=(value)
      @evaluation_max_iterations = value
      notify_change
    end

    def deprecation_behavior=(value)
      @deprecation_behavior = value
      notify_change
    end

    def asciimath_cache_size=(value)
      @asciimath_cache_size = validate_asciimath_cache_size(value)
      notify_change
    end

    def asciimath_engine=(value)
      @asciimath_engine = validate_asciimath_engine(value)
      notify_change
    end

    def snapshot
      data = {
        locale: @locale,
        evaluation_max_iterations: @evaluation_max_iterations,
        deprecation_behavior: @deprecation_behavior,
        asciimath_cache_size: @asciimath_cache_size,
        asciimath_engine: @asciimath_engine,
      }
      if defined?(Ractor) && Ractor.shareable?(@number_formatter)
        data[:number_formatter] = @number_formatter
      end
      defined?(Ractor) ? Ractor.make_shareable(data) : data
    end

    def deprecation
      Deprecation
    end

    # Without a locale the formatter's locale table is not loaded.
    def decimal
      return DEFAULT_DECIMAL if locale.nil?

      Formatter::SupportedLocales.parsing_decimal_for(locale, default: DEFAULT_DECIMAL)
    end

    private

    def notify_change
      Plurimath::Context.publish_snapshot!
    end

    def validate_asciimath_cache_size(value)
      return value if value.is_a?(Integer) && value >= 0

      raise ConfigurationError.new(:invalid_asciimath_cache_size, value: value)
    end

    def validate_asciimath_engine(value)
      return value if ASCIIMATH_ENGINES.include?(value)

      raise ConfigurationError.new(
        :unsupported_asciimath_engine,
        value: value,
        supported: ASCIIMATH_ENGINES,
      )
    end
  end
end
