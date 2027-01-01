# frozen_string_literal: true

module Plurimath
  # The Typst math notation (docs/typst.adoc, plurimath#855).
  #
  # Typst::Parser reads one Typst math equation (`$...$` inline, `$ ... $`
  # block, or bare math content) into a syntax tree, and Typst::Mapper maps
  # it to a Plurimath::Math::Formula. Formula#to_typst writes a Formula back
  # as Typst math source through Typst::Writer.
  class Typst
    autoload :Constants, "#{__dir__}/typst/constants"
    autoload :SymbolTable, "#{__dir__}/typst/symbol_table"
    autoload :Ast, "#{__dir__}/typst/ast"
    autoload :Lexer, "#{__dir__}/typst/lexer"
    autoload :Parser, "#{__dir__}/typst/parser"
    autoload :Mapper, "#{__dir__}/typst/mapper"
    autoload :Writer, "#{__dir__}/typst/writer"
    autoload :ParseError, "#{__dir__}/typst/parse_error"
    autoload :UnsupportedError, "#{__dir__}/typst/unsupported_error"

    attr_accessor :text

    def initialize(text)
      @text = text
    end

    def to_formula
      Parser.new(text).parse
    end
  end
end
