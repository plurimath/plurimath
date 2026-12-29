# frozen_string_literal: true

module Plurimath
  module Math
    class ParseError < Plurimath::Error
      # Structured refusal diagnostics, nil when the underlying parser
      # reports none (the XML parse error behind MathML and OMML, for
      # instance). +byte_offset+ and +char_offset+ are zero-based offsets
      # into the input; +category+ is the refusal category a parser names
      # (a pma rule, for instance).
      attr_reader :byte_offset, :char_offset, :category

      def initialize(text, type, byte_offset: nil, char_offset: nil,
                     category: nil)
        @text = text
        @type = type.to_sym
        @byte_offset = byte_offset
        @char_offset = char_offset
        @category = category
        super(@type == :invalid_unitsml ? unitsml_message : parsing_message)
      end

      class << self
        # A ParseError for +text+ +type+ carrying the diagnostics of the
        # lower parser error +error+, which stays reachable as the Ruby
        # exception cause.
        def from_error(text, type, error)
          new(text, type, **diagnostics_of(error))
        end

        private

        # The diagnostics +error+ (or an error in its Ruby cause chain)
        # exposes: the offsets and category of a parser error that records
        # them, else the position of a Parslet/Parsanol parse failure cause.
        def diagnostics_of(error)
          chain = error_chain(error)
          byte_offset, char_offset =
            if records_offsets?(chain)
              recorded_offsets(chain)
            else
              failure_offsets(chain)
            end
          {
            byte_offset: byte_offset,
            char_offset: char_offset,
            category: first_non_nil(chain, :category),
          }
        end

        # +error+ and its Ruby cause chain, each exception once.
        def error_chain(error)
          chain = []
          seen = {}.compare_by_identity
          until error.nil? || seen.key?(error)
            seen[error] = true
            chain << error
            error = error.cause
          end
          chain
        end

        # True when an error in +chain+ records its own offsets (Amath,
        # Latexmath, Umath), even nil ones: its nil means the parser reports
        # no rejection position.
        def records_offsets?(chain)
          chain.any? do |error|
            error.respond_to?(:byte_offset) || error.respond_to?(:char_offset)
          end
        end

        # Offsets recorded by a parser error in +chain+ (Amath, Latexmath,
        # Umath), if any.
        def recorded_offsets(chain)
          [first_non_nil(chain, :byte_offset),
           first_non_nil(chain, :char_offset)]
        end

        # The first non-nil +attribute+ an object in +chain+ exposes.
        def first_non_nil(chain, attribute)
          chain.each do |error|
            next unless error.respond_to?(attribute)

            value = error.public_send(attribute)
            return value unless value.nil?
          end
          nil
        end

        # Offsets from the failure cause of a Parslet::ParseFailed or
        # Parsanol::ParseFailed in +chain+.
        def failure_offsets(chain)
          chain.each do |error|
            next unless error.respond_to?(:parse_failure_cause)

            offsets = cause_offsets(error.parse_failure_cause)
            return offsets unless offsets.first.nil?
          end
          [nil, nil]
        end

        # [byte_offset, char_offset] of a Parslet/Parsanol cause, whose
        # position is a position object or a byte offset into its source.
        def cause_offsets(cause)
          return [nil, nil] if cause.nil?

          position = cause_position(cause)
          return [nil, nil] if position.nil?

          if position.respond_to?(:bytepos)
            byte = position.bytepos
            return [nil, nil] if byte.nil?

            [byte, (position.charpos if position.respond_to?(:charpos))]
          else
            [position, source_char_offset(cause, position)]
          end
        end

        def cause_position(cause)
          return cause.position if cause.respond_to?(:position)
          return cause.pos if cause.respond_to?(:pos)

          nil
        end

        def source_char_offset(cause, byte)
          source = cause.respond_to?(:source) ? cause.source : nil
          input = source.respond_to?(:input) ? source.input : nil
          return unless input.is_a?(String) && byte.is_a?(Integer)

          input.byteslice(0, byte.clamp(0, input.bytesize)).to_s.length
        end
      end

      def parsing_message
        <<~MESSAGE
          [plurimath] Error: Failed to parse the following formula with type `#{@type}`.
          [plurimath] Please first manually validate the formula.
          #{generic_part}
          ---- FORMULA BEGIN ----
          #{@text}
          ---- FORMULA END ----
        MESSAGE
      end

      def unitsml_message
        <<~MESSAGE
          [plurimath] Invalid formula `#{@text}`.
          [plurimath] The use of a variable as an exponent is not valid.
          #{generic_part}
        MESSAGE
      end

      def generic_part
        <<~MESSAGE.rstrip
          [plurimath] If this is a bug, please report the formula at our issue tracker at:
          [plurimath] https://github.com/plurimath/plurimath/issues
        MESSAGE
      end
    end
  end

  ParseError = Math::ParseError
end
