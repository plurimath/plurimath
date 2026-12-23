# frozen_string_literal: true

module Plurimath
  class Configuration
    DEFAULT_DECIMAL = "."

    # Cap on bounded sum/prod iterations, guarding the untrusted-document
    # evaluation path against runaway loops. Set to nil to disable the cap.
    DEFAULT_MAX_ITERATIONS = 100_000

    attr_reader :number_formatter, :locale, :evaluation_max_iterations

    def initialize(locale: nil, number_formatter: nil,
                   evaluation_max_iterations: DEFAULT_MAX_ITERATIONS)
      @locale = locale
      @number_formatter = number_formatter
      @evaluation_max_iterations = evaluation_max_iterations
    end

    def self.from_snapshot(snapshot)
      snapshot ||= {}
      new(
        locale: snapshot[:locale],
        number_formatter: snapshot[:number_formatter],
        evaluation_max_iterations: snapshot.fetch(
          :evaluation_max_iterations, DEFAULT_MAX_ITERATIONS
        ),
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

    def snapshot
      data = {
        locale: @locale,
        evaluation_max_iterations: @evaluation_max_iterations,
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

      Formatter::SupportedLocales.decimal_for(locale, default: DEFAULT_DECIMAL)
    end

    private

    def notify_change
      return unless defined?(Plurimath) &&
        Plurimath.respond_to?(:publish_configuration_snapshot!)

      Plurimath.publish_configuration_snapshot!
    end
  end
end
