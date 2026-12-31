# frozen_string_literal: true

require "spec_helper"
require "digest"
require "plurimath/evaluation_request"

# Replays the local PM 1011 / PM 1012 evaluation corpus generations. Each
# generation is a sealed local fixture (spec/fixtures/evaluation); the frozen
# plurimath-testsuite evaluation corpus is not modified. Regenerate with
# bundle exec ruby -Ilib spec/support/generate_pm_corpus.rb.
RSpec.describe Plurimath::EvaluationRequest do
  %w[pm-1011-series-v1 pm-1012-constraints-v1].each do |name|
    context name do
      let(:fixture) do
        JSON.parse(
          File.read(File.expand_path("../fixtures/evaluation/#{name}.json", __dir__)),
        )
      end

      it "seals its case set" do
        cases = fixture.fetch("cases")
        expect(fixture.fetch("schema")).to eq("plurimath.evaluation-generation/1")
        expect(fixture.fetch("generation")).to eq(name)
        expect(cases.map { |row| row.fetch("id") }.uniq.length).to eq(cases.length)
        expect(cases.length).to eq(fixture.fetch("seal").fetch("cases"))
        digest = Digest::SHA256.hexdigest(
          described_class.canonical(cases),
        )
        expect("sha256:#{digest}").to eq(fixture.fetch("seal").fetch("cases_sha256"))
      end
    end

    rows = JSON.parse(
      File.read(File.expand_path("../fixtures/evaluation/#{name}.json", __dir__)),
    ).fetch("cases")
    context "#{name} replay" do
      rows.each do |row|
        it "replays #{row.fetch('id')}" do
          request = row.fetch("request_json") do
            JSON.generate(row.fetch("request"))
          end
          response = JSON.parse(described_class.call(request))
          expect(response["schema"]).to eq(row.fetch("request").fetch("schema"))
          expect(described_class.call(request)).to eq(row.fetch("expected_wire"))
        end
      end
    end
  end
end
