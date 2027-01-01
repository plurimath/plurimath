# frozen_string_literal: true

module Plurimath
  module Math
    module Compile
      # A structured refusal of one contract call. It is a plain immutable
      # value, not a LutaML model. +cause+ is the underlying exception
      # object in Ruby and its class name in #to_h; offsets and category are
      # the ParseError diagnostics of plurimath#817, nil when the underlying
      # parser reports none.
      class Diagnostic
        attr_reader :code, :message, :byte_offset, :char_offset, :category,
                    :cause

        def initialize(code:, message:, byte_offset: nil, char_offset: nil,
                       category: nil, cause: nil)
          @code = code
          @message = message.to_s.freeze
          @byte_offset = byte_offset
          @char_offset = char_offset
          @category = category
          @cause = cause
          freeze
        end

        def to_h
          {
            "code" => code,
            "message" => message,
            "byte_offset" => byte_offset,
            "char_offset" => char_offset,
            "category" => category,
            "cause" => cause&.class&.name,
          }
        end
      end
    end
  end
end
