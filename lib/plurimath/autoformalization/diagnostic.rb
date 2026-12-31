# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # A structured diagnostic of one normalization, Lean parse or alignment
    # call. A plain immutable value (not a LutaML model). Offsets and
    # category are the ParseError diagnostics of plurimath#817 when the
    # underlying parser reports them, nil otherwise. #to_h is
    # JSON-serializable with String keys and always carries every field.
    class Diagnostic
      attr_reader :code, :message, :char_offset, :byte_offset, :category,
                  :cause

      def initialize(code:, message:, char_offset: nil, byte_offset: nil,
                     category: nil, cause: nil)
        @code = code.to_s.freeze
        @message = message.to_s.freeze
        @char_offset = char_offset
        @byte_offset = byte_offset
        @category = category&.to_s&.freeze
        @cause = cause
        freeze
      end

      def to_h
        {
          "code" => code,
          "message" => message,
          "char_offset" => char_offset,
          "byte_offset" => byte_offset,
          "category" => category,
          "cause" => cause&.class&.name,
        }
      end
    end
  end
end
