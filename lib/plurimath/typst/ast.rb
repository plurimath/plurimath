# frozen_string_literal: true

module Plurimath
  class Typst
    # The syntax tree built by Typst::Parser and mapped to a Formula by
    # Typst::Mapper. Each node mirrors one construct of Typst's math grammar.
    module Ast
      Sequence = Struct.new(:items)
      Letter = Struct.new(:value)
      Ident = Struct.new(:name, :position)
      Number = Struct.new(:value)
      Str = Struct.new(:value)
      Symbol = Struct.new(:value)
      Shorthand = Struct.new(:text, :value)
      Delimited = Struct.new(:open, :body, :close)
      Frac = Struct.new(:numerator, :denominator)
      Attach = Struct.new(:base, :top, :bottom, :primes)
      Primes = Struct.new(:amount)
      Root = Struct.new(:kind, :radicand)
      Call = Struct.new(:callee, :args, :position)
      Args = Struct.new(:positional, :named)
      Row = Struct.new(:cells)
      Named = Struct.new(:name, :value)
      Linebreak = Struct.new(:value)
      Align = Struct.new(:value)
      Code = Struct.new(:text, :position)
    end
  end
end
