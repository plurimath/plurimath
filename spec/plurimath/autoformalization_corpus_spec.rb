# frozen_string_literal: true

require "spec_helper"
require "json"

AUTOFORMALIZATION_CORPUS_PATH = File.expand_path(
  "../fixtures/autoformalization/corpus-v1.json", __dir__
).freeze
AUTOFORMALIZATION_CORPUS_V1 = JSON.parse(
  File.read(AUTOFORMALIZATION_CORPUS_PATH),
).freeze

RSpec.describe "Autoformalization corpus v1" do # rubocop:disable RSpec/DescribeClass
  def subset_match?(expect, actual)
    case expect
    when Hash
      expect.all? do |key, value|
        actual.is_a?(Hash) && actual.key?(key) &&
          subset_match?(value, actual[key])
      end
    when Array
      actual.is_a?(Array) && expect.length == actual.length &&
        expect.zip(actual).all? { |e, a| subset_match?(e, a) }
    else
      expect == actual
    end
  end

  it "declares the corpus schema and unique cases across kinds" do
    expect(AUTOFORMALIZATION_CORPUS_V1.fetch("schema")).to eq("plurimath.autoformalization.corpus/1")
    cases = AUTOFORMALIZATION_CORPUS_V1.fetch("cases")
    ids = cases.map { |row| row.fetch("id") }
    expect(ids.uniq).to eq(ids)
    expect(cases.map { |row| row.fetch("kind") }.uniq).to include(
      "positive", "negative", "parse-error", "unsupported", "units"
    )
  end

  AUTOFORMALIZATION_CORPUS_V1.fetch("cases").each do |row|
    it "replays #{row.fetch('id')} (#{row.fetch('kind')})" do
      informal = row.fetch("informal")
      report = Plurimath::Autoformalization.align(
        informal.fetch("text"), row.fetch("lean"),
        notation: informal.fetch("notation")
      )
      actual = {
        "status" => report.status.to_s,
        "diagnostic_codes" => report.diagnostics.map(&:code),
        "checks" => report.checks.to_h do |check|
          [check.name, check.status.to_s]
        end,
      }
      expect(subset_match?(row.fetch("expect"), actual)).to be(true),
        "expected #{row.fetch('expect').inspect} to match #{actual.inspect}"
      document = report.to_h
      expect(JSON.parse(JSON.generate(document))).to eq(document)
      expect(document["status"]).to eq(report.status.to_s)
      expect(document["checks"].map { |check| check["name"] }).to eq(
        Plurimath::Autoformalization::Alignment::CHECK_NAMES,
      )
    end
  end

  it "is deterministic for a replayed positive pair" do
    row = AUTOFORMALIZATION_CORPUS_V1.fetch("cases").find do |candidate|
      candidate.fetch("id") == "positive-sq-nonneg"
    end
    informal = row.fetch("informal")
    first = Plurimath::Autoformalization.align(
      informal.fetch("text"), row.fetch("lean"),
      notation: informal.fetch("notation")
    )
    second = Plurimath::Autoformalization.align(
      informal.fetch("text"), row.fetch("lean"),
      notation: informal.fetch("notation")
    )
    expect(second.to_h).to eq(first.to_h)
  end
end
