# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Latex do # rubocop:disable RSpec/DescribeString
  # Every stage command the grammar now reads, mapped through the closest
  # existing Plurimath node (Latex::Mapper COMMAND_ALIASES, ENVIRONMENT_CLASSES
  # and the generic FontStyle fallback): the parse accepts it and every
  # writer produces output from the formula.
  {
    "a \\pod 3" => "mod",
    "\\dfrac{a}{b}" => "frac",
    "\\tfrac{a}{b}" => "frac",
    "\\dbinom{a}{b}" => "mtable",
    "\\tbinom{a}{b}" => "mtable",
    "\\frac12" => "mfrac",
    "\\textcolor{red}{x}" => "x",
    "\\colorbox{teal}{B}" => "B",
    "\\fcolorbox{blue}{red}{C}" => "C",
    "\\bcancel{5}" => "5",
    "\\xcancel{5}" => "5",
    "\\vphantom{x}" => "mphantom",
    "\\hphantom{x}" => "mphantom",
    "\\begin{aligned} a &= 1 \\end{aligned}" => "mtable",
    "\\begin{gathered} x = 1 \\end{gathered}" => "mtable",
    "\\begin{gather} x \\end{gather}" => "mtable",
    "\\begin{equation} x \\end{equation}" => "mtable",
    "\\begin{rcases} a & b \\end{rcases}" => "mtable",
    "\\cr" => nil,
    "\\tiny x" => "mi",
    "\\Huge x" => "mi",
    "\\texttt{12345}" => "mrow",
    "\\mathscr{C}" => "mi",
    "\\boldsymbol{\\alpha}" => "mi",
    "\\it x" => "mi",
    "\\big| x \\big|" => "mi",
    "\\xrightarrow[ab]{ABC}" => "msubsup",
    "\\overrightarrow{AB}" => "mover",
    "\\mathop{x}" => "mi",
    "\\llap{f}" => "f",
    "\\smash[b]{2}" => "2",
    "{1 \\atop 2}" => "mfrac",
    "\\kern1em" => nil,
    "\\hspace*{1em}" => nil,
    "\\sum\\nolimits_2^3" => nil,
    "\\operatorname g (z)" => "g",
    "\\operatorname*{asin} x" => "asin",
    "\\lvert a \\rvert" => "|",
    "\\longrightarrow" => nil,
    "\\updownarrow" => nil,
    "\\nobreak" => nil,
  }.each do |source, needle|
    context source.inspect do
      it "parses and renders MathML" do
        formula = Plurimath::Math.parse(source, :latex)
        expect(formula).to be_a(Plurimath::Math::Formula)
        mathml = formula.to_mathml
        expect(mathml).to include("</math>")
        expect(mathml.include?(needle)).to be(true) if needle
      end
    end
  end

  describe "writers" do
    it "renders the new vocabulary through every writer without crashing" do
      sources = [
        "\\begin{alignedat}{3} a &= 1 \\end{alignedat}",
        "\\dfrac{\\frac{a}{b}}{\\frac{c}{d}}",
        "\\begin{array}{cc} a \\bmod 2 & b \\pod 3 \\end{array}",
        "\\xrightleftarrows{} B",
        "\\smash{2}",
        "\\tiny a+b",
        "\\tag{$+$hi} \\frac{x^2}{y}",
      ]
      sources.each do |source|
        formula = Plurimath::Math.parse(source, :latex)
        expect(formula.to_mathml).to include("</math>")
        expect(Array(formula.to_omml)).not_to be_empty
        expect(formula.to_html).not_to be_empty
      end
    end
  end
end
