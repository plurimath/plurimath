# frozen_string_literal: true

require "json"

module Plurimath
  module Autoformalization
    # JSON wire entry for the autoformalization contract
    # (plurimath.autoformalization/1, plurimath#849). Call it with one
    # request document as a JSON string:
    #
    #   Plurimath::Autoformalization.request(
    #     '{"schema":"plurimath.autoformalization/1","operation":"align",' \
    #     '"informal":"\\forall x \\in \\mathbb{R}, x^2 \\ge 0",' \
    #     '"notation":"latex",' \
    #     '"lean":"theorem sq (x : ℝ) : x ^ 2 ≥ 0 := by sorry"}'
    #   )
    #
    # It returns the canonical JSON response (keys sorted, no whitespace)
    # and never raises for malformed requests: a malformed envelope is an
    # invalid_request error object. The envelope follows the conventions of
    # the host-compile contract (plurimath#839): a schema String, a closed
    # set of request fields and a deterministic response.
    module Request
      SCHEMA = Autoformalization::SCHEMA
      OPERATIONS = %w[normalize parse_lean align].freeze
      REQUIRED_FIELDS = {
        "normalize" => %w[schema operation text notation].freeze,
        "parse_lean" => %w[schema operation lean].freeze,
        "align" => %w[schema operation informal notation lean].freeze,
      }.freeze
      ALLOWED_FIELDS = {
        "normalize" => %w[schema operation text notation targets].freeze,
        "parse_lean" => %w[schema operation lean].freeze,
        "align" => %w[schema operation informal notation lean targets].freeze,
      }.freeze
      private_constant :OPERATIONS, :REQUIRED_FIELDS, :ALLOWED_FIELDS

      module_function

      # Run +json+ (a String holding one request object) and return the
      # canonical JSON response string. Never raises for malformed input.
      def call(json)
        canonical(response(json))
      end

      def response(json)
        dispatch(json)
      rescue JSON::ParserError, EncodingError, ArgumentError
        invalid_request("request is not valid JSON")
      end

      def dispatch(json)
        return invalid_request("request must be a JSON string") unless json.is_a?(String)

        request = JSON.parse(json)
        return invalid_request("request must be a JSON object") unless request.is_a?(Hash)
        return invalid_request("request schema must be #{SCHEMA}") unless request["schema"] == SCHEMA

        operation = request["operation"]
        unless OPERATIONS.include?(operation)
          return invalid_request(
            "request operation must be one of: #{OPERATIONS.join(', ')}",
          )
        end

        field_error = request_field_error(request, operation)
        return invalid_request(field_error) if field_error

        run(operation, request)
      end

      def request_field_error(request, operation)
        missing = REQUIRED_FIELDS.fetch(operation) - request.keys
        unless missing.empty?
          return "missing request field(s) for #{operation}: " \
                 "#{missing.sort.join(', ')}"
        end

        unknown = request.keys - ALLOWED_FIELDS.fetch(operation)
        return if unknown.empty?

        "unknown request field(s) for #{operation}: #{unknown.sort.join(', ')}"
      end

      def run(operation, request)
        case operation
        when "normalize" then run_normalize(request)
        when "parse_lean" then run_parse_lean(request)
        when "align" then run_align(request)
        end
      end

      def run_normalize(request)
        form = Autoformalization.normalize(
          request["text"], request["notation"],
          targets: request.fetch("targets", Autoformalization::DEFAULT_TARGETS)
        )
        result = form.to_h.except("schema", "operation", "ok")
        envelope("normalize", form.ok?, result)
      end

      def run_parse_lean(request)
        result = Autoformalization.parse_lean(request["lean"])
        envelope("parse_lean", result.ok?, result.to_h)
      end

      def run_align(request)
        report = Autoformalization.align(
          request["informal"], request["lean"],
          notation: request["notation"],
          targets: request.fetch("targets", Autoformalization::DEFAULT_TARGETS)
        )
        result = report.to_h.except("schema", "operation")
        envelope("align", report.aligned?, result)
      end

      def envelope(operation, success, result)
        {
          "schema" => SCHEMA,
          "operation" => operation,
          "ok" => success,
          "result" => result,
          "error" => nil,
        }
      end

      def invalid_request(message)
        {
          "schema" => SCHEMA,
          "operation" => nil,
          "ok" => false,
          "result" => nil,
          "error" => { "code" => "invalid_request", "message" => message },
        }
      end

      # Canonical JSON: sorted keys at every level, no whitespace.
      def canonical(value)
        ordered = lambda do |item|
          case item
          when Hash
            item.keys.sort.to_h { |key| [key, ordered.call(item[key])] }
          when Array then item.map { |child| ordered.call(child) }
          else item
          end
        end
        JSON.generate(ordered.call(value))
      end
      private_class_method :canonical
    end
  end
end
