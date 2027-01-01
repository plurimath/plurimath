# frozen_string_literal: true

require "spec_helper"

# Local, additive statement corpus for the proof-interchange layer
# (docs/proof-interchange.adoc). Each fixture is parsed twice for
# determinism, written to every presentation target and written back to
# Lean/Metamath, which must reparse to the same declarations.
# rubocop:disable RSpec/DescribeClass
RSpec.describe "Proof-interchange corpus" do
  fixtures = File.expand_path("../fixtures/proof-interchange", __dir__)

  describe "Lean fixtures" do
    Dir[File.join(fixtures, "lean", "*.lean")].each do |path|
      it "parses and writes #{File.basename(path)}" do
        source = File.read(path)
        formula = Plurimath::Math.parse(source, :lean)
        expect(formula.value).not_to be_empty
        expect(formula.value).to all(be_a(Plurimath::Lean::Statement))

        rewritten = formula.to_lean(proof: :preserve)
        expect(Plurimath::Math.parse(source, :lean).to_lean(proof: :preserve))
          .to eq(rewritten)
        reparsed = Plurimath::Math.parse(rewritten, :lean)
        expect(reparsed.value.map { |s| [s.kind, s.name] })
          .to eq(formula.value.map { |s| [s.kind, s.name] })

        writers = %i[to_latex to_mathml to_asciimath to_unicodemath to_omml to_html]
        writers.each do |writer|
          expect(formula.public_send(writer)).not_to be_empty
        end
        expect(formula.to_mathml).to include("<math")
        formula.value.each do |statement|
          expect(Plurimath::Math::Formula.new([statement]).to_openmath)
            .to include("<OMOBJ")
        end
      end
    end
  end

  # rubocop:enable RSpec/DescribeClass

  describe "Metamath fixtures" do
    Dir[File.join(fixtures, "metamath", "*.mm")].each do |path|
      it "parses and writes #{File.basename(path)}" do
        source = File.read(path)
        formula = Plurimath::Math.parse(source, :metamath)
        expect(formula.value).not_to be_empty
        expect(formula.value).to all(be_a(Plurimath::Metamath::Theorem))

        rewritten = formula.to_metamath
        reparsed = Plurimath::Math.parse(rewritten, :metamath)
        expect(reparsed.value.map(&:label)).to eq(formula.value.map(&:label))
        expect(reparsed.value.map(&:kind)).to eq(formula.value.map(&:kind))

        formula.value.each do |theorem|
          expect(theorem.to_latex).not_to be_empty
          expect(Plurimath::Math::Formula.new([theorem]).to_mathml)
            .to include("<math")
          expect(Plurimath::Math::Formula.new([theorem]).to_openmath)
            .to include("<OMOBJ")
        end
      end
    end
  end
end
