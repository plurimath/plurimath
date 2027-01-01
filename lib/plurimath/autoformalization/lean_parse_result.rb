# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # The outcome of parsing one Lean statement string: +status+ is :parsed,
    # :unparseable or :unsupported; +statement+ is the LeanStatement when
    # one was built; +diagnostics+ explains a refusal.
    class LeanParseResult
      STATUSES = %i[parsed unparseable unsupported].freeze

      attr_reader :status, :statement, :diagnostics

      def initialize(status:, statement: nil, diagnostics: [])
        unless STATUSES.include?(status)
          raise ArgumentError, "unknown Lean parse status #{status.inspect}"
        end

        @status = status
        @statement = statement
        @diagnostics = Array(diagnostics).freeze
        freeze
      end

      def ok?
        status == :parsed
      end

      def unparseable?
        status == :unparseable
      end

      def unsupported?
        status == :unsupported
      end

      def to_h
        {
          "status" => status.to_s,
          "lean" => statement&.to_h,
          "diagnostics" => diagnostics.map(&:to_h),
        }
      end
    end
  end
end
