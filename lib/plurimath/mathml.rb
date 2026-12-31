# frozen_string_literal: true

module Plurimath
  class Mathml
    autoload :Constants, "#{__dir__}/mathml/constants"
    autoload :FormulaTransformation, "#{__dir__}/mathml/formula_transformation"
    autoload :IntentGrammar, "#{__dir__}/mathml/intent_grammar"
    autoload :Parser, "#{__dir__}/mathml/parser"
    autoload :Translator, "#{__dir__}/mathml/translator"
    autoload :UncertaintyMarker, "#{__dir__}/mathml/uncertainty_marker"
    autoload :Utility, "#{__dir__}/mathml/utility"

    attr_accessor :text

    def initialize(text)
      @text = text
    end

    def to_formula
      Parser.new(text).parse
    end
  end
end
