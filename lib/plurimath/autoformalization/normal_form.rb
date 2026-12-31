# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # The outcome of one normalize call: the parsed Plurimath model (not
    # JSON-serializable, kept as a Ruby object), the canonical outputs of the
    # requested target notations, tree statistics and structured diagnostics.
    # A value is frozen at creation and deterministic for the same input.
    class NormalForm
      attr_reader :notation, :text, :model, :outputs, :stats, :diagnostics

      def initialize(notation:, text:, model: nil, outputs: {},
                     stats: nil, diagnostics: [])
        @notation = notation&.to_s&.freeze
        @text = text
        @model = model
        @outputs = outputs.transform_keys(&:to_s).transform_values(&:freeze)
          .freeze
        @stats = stats&.freeze
        @diagnostics = Array(diagnostics).freeze
        freeze
      end

      def ok?
        diagnostics.empty?
      end

      def failure?
        !ok?
      end

      # The canonical normal form string: the AsciiMath output, when it was
      # requested (it is part of the default targets).
      def normal_form
        outputs["asciimath"]
      end

      def to_h
        {
          "schema" => Autoformalization::SCHEMA,
          "operation" => "normalize",
          "ok" => ok?,
          "notation" => notation,
          "normal_form" => normal_form,
          "outputs" => outputs,
          "stats" => stats,
          "diagnostics" => diagnostics.map(&:to_h),
        }
      end
    end
  end
end
