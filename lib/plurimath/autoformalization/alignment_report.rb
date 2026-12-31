# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # The deterministic report of one align call. +status+ is :aligned,
    # :misaligned, :unparseable or :unsupported; +checks+ holds one Check
    # per named check in a fixed order; +differences+ the structural
    # differences the failed checks found; +diagnostics+ the structured
    # refusals. #to_h is JSON-serializable with String keys.
    class AlignmentReport
      STATUSES = %i[aligned misaligned unparseable unsupported].freeze

      attr_reader :status, :checks, :differences, :diagnostics, :normal_form,
                  :lean_parse_result, :notation, :informal_text, :lean_text

      # rubocop:disable-next Metrics/ParameterLists
      def initialize(status:, checks:, differences:, diagnostics:,
                     normal_form:, lean_parse_result:, notation:,
                     informal_text:, lean_text:)
        unless STATUSES.include?(status)
          raise ArgumentError, "unknown alignment status #{status.inspect}"
        end

        @status = status
        @checks = Array(checks).freeze
        @differences = Array(differences).freeze
        @diagnostics = Array(diagnostics).freeze
        @normal_form = normal_form
        @lean_parse_result = lean_parse_result
        @notation = notation.to_s.freeze
        @informal_text = informal_text
        @lean_text = lean_text
        freeze
      end

      def aligned?
        status == :aligned
      end

      def misaligned?
        status == :misaligned
      end

      def unparseable?
        status == :unparseable
      end

      def unsupported?
        status == :unsupported
      end

      # The parsed Lean statement, or nil when it could not be parsed.
      def lean
        lean_parse_result&.statement
      end

      # The canonical AsciiMath normal form of the informal statement, or
      # nil when normalization failed.
      def normalized_informal
        return nil unless normal_form&.ok?

        normal_form.normal_form
      end

      def check(name)
        checks.find { |check| check.name == name.to_s }
      end

      def to_h
        {
          "schema" => Autoformalization::SCHEMA,
          "operation" => "align",
          "status" => status.to_s,
          "aligned" => aligned?,
          "informal" => informal_to_h,
          "lean" => lean_parse_result&.statement&.to_h,
          "checks" => checks.map(&:to_h),
          "differences" => differences.map(&:to_h),
          "diagnostics" => diagnostics.map(&:to_h),
        }
      end

      private

      def informal_to_h
        {
          "notation" => normal_form&.notation || notation,
          "text" => informal_text.is_a?(String) ? informal_text : nil,
          "normal_form" => normalized_informal,
          "normalized" => normal_form&.ok? ? normal_form.outputs : nil,
          "stats" => normal_form&.stats,
        }
      end
    end
  end
end
