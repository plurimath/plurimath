# frozen_string_literal: true

require "json"

module Plurimath
  # JSON wire entry for the deterministic host-compile contract
  # (plurimath#839). Call it with one request object as a JSON string:
  #
  #   Plurimath::CompilationRequest.call(
  #     '{"schema":"plurimath.compile/1","operation":"compile",' \
  #     '"text":"\\frac{a}{b}","from":"latex","to":"mathml"}'
  #   )
  #
  # It returns the canonical JSON response (keys sorted, no timestamps) and
  # never raises for malformed requests: a bad envelope is reported as an
  # invalid_request error object. Envelope failures carry code
  # "invalid_request"; every other failure is the Diagnostic of the
  # underlying Compile call. See docs/llm-contract.adoc.
  module CompilationRequest
    SCHEMA = Plurimath::Math::Compile::SCHEMA
    OPERATIONS = %w[validate normalize compile].freeze
    REQUIRED_FIELDS = {
      "validate" => %w[schema operation text notation].freeze,
      "normalize" => %w[schema operation text notation].freeze,
      "compile" => %w[schema operation text from to].freeze,
    }.freeze
    ALLOWED_FIELDS = {
      "validate" => %w[schema operation text notation options].freeze,
      "normalize" => %w[schema operation text notation options].freeze,
      "compile" => %w[schema operation text from to options].freeze,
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

      schema = request["schema"]
      return invalid_request("request schema must be #{SCHEMA}") unless schema == SCHEMA

      operation = request["operation"]
      unless OPERATIONS.include?(operation)
        return invalid_request(
          "request operation must be one of: #{OPERATIONS.join(', ')}",
        )
      end

      field_error = request_field_error(request, operation)
      return invalid_request(field_error) if field_error

      run(operation, request).to_h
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
      options = request.fetch("options", {})
      case operation
      when "validate"
        Plurimath::Math::Compile.validate(request["text"], request["notation"],
                                          options: options)
      when "normalize"
        Plurimath::Math::Compile.normalize(request["text"], request["notation"],
                                           options: options)
      when "compile"
        Plurimath::Math::Compile.compile(
          request["text"],
          from: request["from"],
          to: request["to"],
          options: options,
        )
      end
    end

    def invalid_request(message)
      diagnostic = Math::Compile::Diagnostic.new(code: "invalid_request",
                                                 message: message)
      Math::Compile::Result.new(operation: nil, error: diagnostic).to_h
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
