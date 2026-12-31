# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # One named alignment check. +status+ is :pass, :fail or :skipped;
    # +details+ is a JSON-serializable Hash (String keys) or nil. A skipped
    # check records why it did not apply in details["reason"].
    class Check
      STATUSES = %i[pass fail skipped].freeze

      attr_reader :name, :status, :details

      def initialize(name:, status:, details: nil)
        unless STATUSES.include?(status)
          raise ArgumentError, "unknown check status #{status.inspect}"
        end

        @name = name.to_s.freeze
        @status = status
        @details = details&.freeze
        freeze
      end

      def pass?
        status == :pass
      end

      def fail?
        status == :fail
      end

      def skipped?
        status == :skipped
      end

      def to_h
        hash = { "name" => name, "status" => status.to_s }
        hash["details"] = details unless details.nil?
        hash
      end
    end
  end
end
