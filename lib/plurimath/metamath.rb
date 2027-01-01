# frozen_string_literal: true

module Plurimath
  # The :metamath notation: a statement-level Metamath database reader and
  # writer (docs/proof-interchange.adoc). It reads the $c/$v/$f/$e/$d/$a/$p
  # structure, scopes, syntax axioms and theorem statements; proofs stay
  # opaque and are never checked.
  class Metamath
    autoload :Hypothesis, "#{__dir__}/metamath/hypothesis"
    autoload :ParseError, "#{__dir__}/metamath/parse_error"
    autoload :Parser, "#{__dir__}/metamath/parser"
    autoload :Syntax, "#{__dir__}/metamath/syntax"
    autoload :Theorem, "#{__dir__}/metamath/theorem"
    autoload :Tokenizer, "#{__dir__}/metamath/tokenizer"
    autoload :UnsupportedError, "#{__dir__}/metamath/unsupported_error"
    autoload :Writer, "#{__dir__}/metamath/writer"

    attr_accessor :text

    def initialize(text)
      @text = text
    end

    def to_formula
      Parser.new(@text).parse
    end
  end
end
