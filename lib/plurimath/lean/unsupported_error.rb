# frozen_string_literal: true

module Plurimath
  class Lean
    # A construct the statement subset does not represent (an unparsed Lean
    # command, an unsupported proof-language feature, or a Formula node with
    # no Lean spelling).
    class UnsupportedError < ParseError; end
  end
end
