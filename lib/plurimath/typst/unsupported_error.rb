# frozen_string_literal: true

module Plurimath
  class Typst
    # Refusal to write a Formula node that Typst has no equivalent for.
    # A Math::ParseError subclass, like Openmath::UnsupportedError, so
    # Formula#to_typst re-raises it rather than wrapping it.
    class UnsupportedError < Math::ParseError; end
  end
end
