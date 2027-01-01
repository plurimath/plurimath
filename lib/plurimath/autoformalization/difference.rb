# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # One structural difference found by a check. +code+ is a stable
    # String identifier (documented in docs/autoformalization.adoc);
    # +detail+ is a human-readable description or nil.
    class Difference
      attr_reader :code, :detail

      def initialize(code:, detail: nil)
        @code = code.to_s.freeze
        @detail = detail&.to_s&.freeze
        freeze
      end

      def to_h
        hash = { "code" => code }
        hash["detail"] = detail unless detail.nil?
        hash
      end
    end
  end
end
