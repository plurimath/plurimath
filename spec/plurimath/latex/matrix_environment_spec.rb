# frozen_string_literal: true

require "spec_helper"
require "latexmath"
require_relative "../../support/shared_corpus"

RSpec.describe Plurimath::Latex::Parser, :shared_corpus do
  let(:matrix_cases) do
    YAML.safe_load_file(
      File.join(SharedCorpus::CORPUS_ROOT, "latex", "matrices.yaml"), aliases: false
    ).fetch("cases")
  end
  let(:matrix_rows) do
    matrix_cases.map { |row| SharedFacadeSuccessors.row("corpus/latex/matrices.yaml", row) }
  end

  %w[latex-matrix-parens latex-matrix-bars].each do |id|
    it "preserves the native matrix model and renderings for #{id}" do
      fixture = matrix_rows.find { |row| row.fetch("id").start_with?(id) }
      skip "Latexmath native extension unavailable" unless Latexmath.native_available?
      allow(Latexmath::Native).to receive(:envelope).and_call_original

      formula = Plurimath::Math.parse(fixture.fetch("input"), :latex)

      expect(Latexmath::Native).to have_received(:envelope)
      expect(formula.value.first).to be_a(Plurimath::Math::Function::Table)
      fixture.fetch("expected").each do |target, output|
        expect(SharedCorpus.render(formula, target, {})).to eq(output)
      end
      expect(CorpusGenerator.serialize_node(formula, id)).to eq(fixture.fetch("model"))
    end
  end
end
