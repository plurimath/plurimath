# frozen_string_literal: true

module Plurimath
  module Math
    module Compile
      # The outcome of one validate, normalize or compile call. A plain
      # immutable value, not a LutaML model. #ok? is true exactly when
      # +error+ is nil; +stats+ and +output+ are strings-keyed plain data so
      # #to_h can be handed to JSON.generate without conversion.
      class Result
        attr_reader :operation, :notation, :output, :stats, :error

        def initialize(operation:, notation: nil, output: nil, stats: nil,
                       error: nil)
          @operation = operation
          @notation = notation
          @output = output&.freeze
          @stats = stats&.freeze
          @error = error
          freeze
        end

        def ok?
          error.nil?
        end

        def failure?
          !ok?
        end

        # The wire shape of the contract (docs/llm-compile.schema.json).
        def to_h
          {
            "schema" => SCHEMA,
            "operation" => operation&.to_s,
            "ok" => ok?,
            "notation" => notation,
            "output" => output,
            "stats" => stats,
            "error" => error&.to_h,
          }
        end
      end
    end
  end
end
