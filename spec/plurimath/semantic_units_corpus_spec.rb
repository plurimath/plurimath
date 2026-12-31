# frozen_string_literal: true

require "spec_helper"

# Replays spec/fixtures/semantic-units/corpus-v1.json against
# Plurimath::SemanticUnits.record. Every row's "expect" is a subset: hashes
# match by key subset and arrays by position with the same length, so a row
# pins the fields it names without freezing unrelated record fields.
RSpec.describe Plurimath::SemanticUnits do
  context "corpus" do
    let(:corpus_path) do
      File.expand_path("../fixtures/semantic-units/corpus-v1.json", __dir__)
    end
    let(:corpus) { JSON.parse(File.read(corpus_path)) }

    def subset_match?(expected, actual)
      case expected
      when Hash
        expected.all? do |key, value|
          actual.is_a?(Hash) && actual.key?(key) &&
            subset_match?(value, actual[key])
        end
      when Array
        actual.is_a?(Array) && actual.length == expected.length &&
          expected.each_with_index.all? do |item, index|
            subset_match?(item, actual[index])
          end
      else
        expected == actual
      end
    end

    def constant(name)
      name.split("::").inject(Object) { |scope, part| scope.const_get(part) }
    end

    def replay_error(row)
      expected = row["error"]
      formula = Plurimath::Math.parse(row["input"], row["type"].to_sym)
      described_class.record(formula)
      "#{row['id']}: expected #{expected['class']} but no error was raised"
    rescue StandardError => e
      return nil if e.is_a?(constant(expected["class"])) &&
        (expected["message"].nil? ||
          e.message.include?(expected["message"]))

      "#{row['id']}: expected #{expected['class']} " \
        "#{expected['message'].inspect}, got #{e.class}: #{e.message}"
    end

    def replay_record(row)
      formula = Plurimath::Math.parse(row["input"], row["type"].to_sym)
      record = described_class.record(formula)
      unless subset_match?(row["expect"], record)
        return "#{row['id']}: record mismatch:\n" \
               "#{JSON.pretty_generate(record)}"
      end
      missing = Array(row["unmapped_includes"]).reject do |expected|
        record["unmapped"].any? { |entry| subset_match?(expected, entry) }
      end
      unless missing.empty?
        return "#{row['id']}: unmapped entries missing: #{missing.inspect}"
      end
      unless JSON.parse(JSON.generate(record)) == record
        return "#{row['id']}: record does not survive JSON serialization"
      end

      nil
    rescue StandardError => e
      "#{row['id']}: raised #{e.class}: #{e.message}"
    end

    def replay_row(row)
      if row["error"]
        replay_error(row)
      else
        replay_record(row)
      end
    end

    it "declares the corpus schema" do
      expect(corpus["schema"]).to eq("plurimath.semantic-units.corpus/1")
      expect(corpus["rows"]).not_to be_empty
    end

    it "replays every row against .record" do
      failures = corpus["rows"].filter_map { |row| replay_row(row) }
      expect(failures).to eq([]), -> { failures.join("\n") }
    end
  end
end
