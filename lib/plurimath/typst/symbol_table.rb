# frozen_string_literal: true

require "json"

module Plurimath
  class Typst
    # Typst math symbol tables.
    #
    # SYMBOLS maps each name in Typst's math symbol module (`sym`,
    # including dot-separated variants) to its Unicode character.
    # WRITER_SYMBOLS maps a Unicode character back to the Typst spelling
    # the writer emits: the Typst math shorthand where one exists (`<=`,
    # `->`, `...`), else the shortest symbol name.
    #
    # The data is symbol_table.json, generated from typst/codex
    # `src/modules/sym.txt` (commit 2e43ab9), the symbol definitions Typst
    # itself uses.
    module SymbolTable
      DATA = Plurimath.shareable(
        JSON.parse(File.read(File.join(__dir__, "symbol_table.json"))).freeze,
      )
      SYMBOLS = DATA.fetch("symbols")
      WRITER_SYMBOLS = DATA.fetch("writer_symbols")
    end
  end
end
