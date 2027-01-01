# frozen_string_literal: true

require "spec_helper"

# The :metamath notation (docs/proof-interchange.adoc): statement-level
# parsing of a Metamath database, its presentation and OpenMath mappings,
# and the Metamath writer round-trip. Proofs stay opaque.
RSpec.describe Plurimath::Metamath do
  let(:database) do
    <<~MM
      $( A minimal propositional database. $)
      $c wff |- ( ) -> $. $v ph ps $. $f wff ph $. $f wff ps $.
      $a wff ( ph -> ps ) $.
      $a ax-1 |- ( ph -> ( ps -> ph ) ) $.
      ${ $e |- ph $. $p id |- ( ph -> ph ) $= ? $. $}
      $d ph ps $.
      $p mp |- ( ph -> ps ) $= ? $.
    MM
  end

  def parse(text)
    Plurimath::Math.parse(text, :metamath)
  end

  def wrap(node)
    Plurimath::Math::Formula.new([node])
  end

  it "is a valid input and output type with a warm sample" do
    expect(Plurimath::Math::VALID_TYPES).to include(metamath: described_class)
    expect(Plurimath::Math::WARM_SAMPLES).to have_key(:metamath)
    sample = Plurimath::Math::WARM_SAMPLES.fetch(:metamath)
    expect { Plurimath::Math.parse(sample, :metamath).to_mathml }.not_to raise_error
  end

  describe "database structure" do
    it "reads axioms, theorems, hypotheses and proof text" do
      formula = parse(database)
      theorems = formula.value
      expect(theorems.map(&:label)).to eq(%w[ax-1 id mp])
      expect(theorems.map(&:kind)).to eq(%i[axiom theorem theorem])
      expect(theorems.map(&:typecode)).to eq(["|-", "|-", "|-"])
      expect(theorems.map(&:proof)).to eq([nil, "?", "?"])

      axiom = theorems.first
      statement = axiom.statement.value.first
      expect(statement).to be_a(Plurimath::Math::Function::Fenced)
      expect(statement.parameter_two.map { |n| n.class.name.split("::").last })
        .to eq(%w[Phi Rightarrow Fenced])

      tied = theorems[1]
      expect(tied.hypotheses.map(&:kind)).to eq(%i[floating floating essential])
      expect(tied.hypotheses.first.variable).to eq("ph")
      expect(tied.hypotheses.last.formula.value.first)
        .to be_a(Plurimath::Math::Symbols::Phi)

      mp = theorems.last
      expect(mp.hypotheses.map(&:kind)).to eq(%i[floating floating])
      expect(mp.disjoint).to eq(["ph ps"])
    end

    it "keeps block-scoped hypotheses and disjoint groups from leaking" do
      source = <<~MM
        $c wff |- $. $v ph ps $. $f wff ph $.
        ${ $f wff ps $. $d ph ps $. $p inner |- ph $= ? $. $}
        $p outer |- ph $= ? $.
      MM
      formula = parse(source)
      inner, outer = formula.value
      expect(inner.hypotheses.map(&:variable)).to eq(%w[ph ps])
      expect(inner.disjoint).to eq(["ph ps"])
      expect(outer.hypotheses.map(&:variable)).to eq(["ph"])
      expect(outer.disjoint).to eq([])
    end

    it "reads a bare expression through the built-in grammar" do
      formula = parse("( ph -> ps )")
      expect(formula.to_latex).to include("\\phi", "\\to", "\\psi")
      expect(formula.to_metamath).to eq("( ph -> ps )")
    end
  end

  describe "presentation and OpenMath" do
    it "renders a theorem as premises and assertion" do
      tied, mp = parse(database).value[1..]
      expect(tied.to_latex).to include("\\vdash", "\\phi", "\\to")
      expect(wrap(tied).to_mathml).to include("&#x22a2;", "&#x3c6;")
      expect(mp.to_latex).to start_with("\\vdash")
      expect(mp.to_asciimath).to include("vdash")
      expect(mp.to_unicodemath).to include("⊢")
      expect(mp.to_html).not_to be_empty
      expect(wrap(mp).to_omml).not_to be_empty
    end

    it "writes the statement and essential hypotheses to OpenMath" do
      tied, mp = parse(database).value[1..]
      expect(wrap(mp).to_openmath).to include("logic1", "implies", "OMV")
      expect(wrap(tied).to_openmath).to include("logic1", "implies")
      expect(wrap(tied).to_openmath.scan("logic1").size).to be >= 2
    end
  end

  describe "Metamath writer" do
    it "round-trips a database through to_metamath" do
      formula = parse(database)
      snippet = formula.to_metamath
      expect(snippet).to include("$c", "$v", "$f wff ph $.", "$e |- ph $.",
                                 "$d ph ps $.", "$p mp |- ( ph -> ps ) $= ? $.",
                                 "$a ax-1 |-")
      reparsed = parse(snippet)
      expect(reparsed.value.map(&:label)).to eq(formula.value.map(&:label))
      expect(reparsed.value).to eq(formula.value)
    end
  end

  describe "errors" do
    it "refuses a statement its syntax does not parse" do
      expect { parse("$c wff |- $. $v ph $. $f wff ph $. $p bad |- ( $= ? $.") }
        .to raise_error(Plurimath::Math::ParseError)
    end

    it "refuses a missing terminator and an unexpected directive" do
      expect { parse("$c wff |- $v ph $.") }
        .to raise_error(Plurimath::Math::ParseError)
      expect { parse("$c wff $. nope") }
        .to raise_error(Plurimath::Math::ParseError)
    end

    it "takes no locale option" do
      expect { Plurimath::Math.parse("( ph -> ps )", :metamath, locale: :fr) }
        .to raise_error(Plurimath::Math::ParseOptionError)
    end
  end

  describe "CLI" do
    it "converts a Metamath expression to LaTeX" do
      require "plurimath/cli"
      expect do
        Plurimath::Cli.start(
          ["convert", "-i", "( ph -> ps )", "-f", "metamath", "-t", "latex"],
        )
      end.to output(/\\phi/).to_stdout
    end
  end
end
