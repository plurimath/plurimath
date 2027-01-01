# frozen_string_literal: true

module Plurimath
  module SemanticUnits
    # Refusal to map a formula shape the semantic-units layer does not
    # cover: only a unit expression, a value with a unit, and a measurement
    # result (with or without a unit) are modelled. A Math::ParseError
    # subclass, so callers rescuing parse errors catch it.
    class UnsupportedError < Math::ParseError; end
  end
end
