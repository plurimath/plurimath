# frozen_string_literal: true

module Plurimath
  class Metamath
    # A Formula node with no Metamath token spelling, or a construct outside
    # the statement-level prototype.
    class UnsupportedError < ParseError; end
  end
end
