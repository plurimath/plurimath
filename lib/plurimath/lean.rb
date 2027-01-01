# frozen_string_literal: true

module Plurimath
  # The :lean notation: a practical Lean 4 statement subset (theorem, lemma,
  # def, example declarations and their type expressions) read into the shared
  # Formula tree and written back to Lean (docs/proof-interchange.adoc).
  # Proof bodies are opaque; nothing here elaborates Lean or checks proofs.
  class Lean
    autoload :Application, "#{__dir__}/lean/application"
    autoload :Binder, "#{__dir__}/lean/binder"
    autoload :Lexer, "#{__dir__}/lean/lexer"
    autoload :ParseError, "#{__dir__}/lean/parse_error"
    autoload :Parser, "#{__dir__}/lean/parser"
    autoload :Quantifier, "#{__dir__}/lean/quantifier"
    autoload :Statement, "#{__dir__}/lean/statement"
    autoload :TypeName, "#{__dir__}/lean/type_name"
    autoload :UnsupportedError, "#{__dir__}/lean/unsupported_error"
    autoload :Writer, "#{__dir__}/lean/writer"

    attr_accessor :text

    def initialize(text)
      @text = text
    end

    def to_formula
      Parser.new(@text).parse
    end
  end
end
