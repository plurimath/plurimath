#!/usr/bin/env ruby
# frozen_string_literal: true

# Summarizes the autoformalization corpus (plurimath#849): runs
# Plurimath::Autoformalization.align over every curated informal-to-Lean
# pair and reports alignment rates, expectation matches, per-kind counts
# and per-check pass/fail/skipped counts. Every number is measured from
# the corpus run; nothing is hardcoded.
#
# Usage:
#   bundle exec ruby -Ilib scripts/autoformalization_report.rb \
#     [--corpus PATH] [--json]
#
#   --corpus PATH  corpus JSON file (default:
#                  spec/fixtures/autoformalization/corpus-v1.json)
#   --json         print the summary as one canonical JSON document
#                  (sorted keys, no whitespace) instead of the text table.
#
# Exit status: 0 when the corpus replays; 1 when any case's status,
# diagnostic codes or expected check statuses differ; 2 on a usage or
# corpus structure error.

require "json"
require "optparse"
require "plurimath"

module AutoformalizationReport
  SCHEMA = "plurimath.autoformalization.corpus-report/1"
  CORPUS_SCHEMA = "plurimath.autoformalization.corpus/1"
  STATUSES = %w[aligned misaligned unparseable unsupported].freeze
  REPO_ROOT = File.expand_path("..", __dir__)
  DEFAULT_CORPUS = File.join(
    REPO_ROOT, "spec/fixtures/autoformalization/corpus-v1.json"
  )

  class Error < StandardError; end

  module_function

  def run(argv)
    options = parse_options(argv)
    summary = summarize(options[:corpus])
    output = options[:json] ? canonical_json(summary) : text_report(summary)
    puts output
    summary["expectation_match"]["matched"] == summary["cases"] ? 0 : 1
  rescue Error, OptionParser::ParseError => e
    warn "autoformalization_report: #{e.message}"
    2
  end

  def parse_options(argv)
    options = { corpus: DEFAULT_CORPUS, json: false }
    parser = OptionParser.new do |opts|
      opts.banner = "Usage: bundle exec ruby -Ilib scripts/autoformalization_report.rb [--corpus PATH] [--json]"
      opts.on("--corpus PATH", "Corpus JSON file to replay") do |path|
        options[:corpus] = File.expand_path(path)
      end
      opts.on("--json", "Print the canonical JSON summary") do
        options[:json] = true
      end
    end
    remaining = parser.parse(argv)
    raise Error, "unexpected argument(s): #{remaining.join(' ')}" unless remaining.empty?

    options
  end

  def summarize(corpus_path)
    corpus = load_corpus(corpus_path)
    results = corpus.fetch("cases").map { |row| evaluate(row) }
    summary = build_summary(results, corpus_path)
    summary["corpus"] = display_path(corpus_path)
    summary
  end

  def load_corpus(corpus_path)
    raise Error, "corpus not found: #{corpus_path}" unless File.file?(corpus_path)

    corpus = JSON.parse(File.read(corpus_path))
    raise Error, "corpus must be a JSON object" unless corpus.is_a?(Hash)
    unless corpus["schema"] == CORPUS_SCHEMA
      raise Error, "corpus schema must be #{CORPUS_SCHEMA}"
    end

    cases = corpus["cases"]
    unless cases.is_a?(Array) && !cases.empty?
      raise Error, "corpus must hold a non-empty cases array"
    end

    validate_cases!(cases)
    corpus
  rescue JSON::ParserError => e
    raise Error, "corpus is not valid JSON: #{e.message}"
  end

  def validate_cases!(cases)
    ids = cases.map { |row| row["id"] if row.is_a?(Hash) }
    raise Error, "every case must be an object with an id" if ids.any?(&:nil?)
    raise Error, "case ids must be unique" unless ids.uniq.length == ids.length

    cases.each do |row|
      informal = row["informal"]
      unless informal.is_a?(Hash) && informal["text"].is_a?(String) &&
          informal["notation"].is_a?(String)
        raise Error, "case #{row['id']}: informal must carry notation and text"
      end
      raise Error, "case #{row['id']}: lean must be a string" unless row["lean"].is_a?(String)
      raise Error, "case #{row['id']}: kind must be a string" unless row["kind"].is_a?(String)
    end
  end

  def evaluate(row)
    informal = row.fetch("informal")
    report = Plurimath::Autoformalization.align(
      informal.fetch("text"), row.fetch("lean"),
      notation: informal.fetch("notation")
    )
    expect = row.fetch("expect", {})
    checks = report.checks.to_h { |check| [check.name, check.status.to_s] }
    diagnostic_codes = report.diagnostics.map(&:code)
    expected_checks = expect.fetch("checks", {})
    {
      "id" => row.fetch("id"),
      "kind" => row.fetch("kind"),
      "status" => report.status.to_s,
      "expected_status" => expect["status"],
      "status_match" => expect["status"].nil? || report.status.to_s == expect["status"],
      "diagnostic_codes" => diagnostic_codes,
      "diagnostics_match" => !expect.key?("diagnostic_codes") ||
        diagnostic_codes == expect["diagnostic_codes"],
      "checks" => checks,
      "checks_match" => expected_checks.all? do |name, status|
        checks[name] == status
      end,
      "normalization_ok" => checks["informal_normalization"] == "pass",
      "differences" => report.differences.map(&:code),
    }
  rescue KeyError => e
    raise Error, "case #{row['id']}: #{e.message}"
  end

  def build_summary(results, corpus_path)
    total = results.length
    status_counts = STATUSES.to_h do |status|
      [status, results.count { |result| result["status"] == status }]
    end
    matched = results.count do |result|
      result["status_match"] && result["diagnostics_match"] &&
        result["checks_match"]
    end
    {
      "schema" => SCHEMA,
      "corpus" => display_path(corpus_path),
      "cases" => total,
      "status_counts" => status_counts,
      "status_rates" => STATUSES.to_h do |status|
        [status, rate(status_counts[status], total)]
      end,
      "aligned_rate" => rate(status_counts["aligned"], total),
      "normalization_success_rate" =>
        rate(results.count { |result| result["normalization_ok"] }, total),
      "expectation_match" => {
        "matched" => matched,
        "total" => total,
        "rate" => rate(matched, total),
      },
      "by_kind" => by_kind(results),
      "checks" => by_check(results),
      "difference_counts" => difference_counts(results),
      "results" => results.map { |result| public_result(result) },
    }
  end

  def by_kind(results)
    results.map { |result| result["kind"] }.uniq.sort.to_h do |kind|
      rows = results.select { |result| result["kind"] == kind }
      counts = STATUSES.to_h do |status|
        [status, rows.count { |result| result["status"] == status }]
      end
      [kind, {
        "cases" => rows.length,
        "status_counts" => counts,
        "aligned_rate" => rate(counts["aligned"], rows.length),
      }]
    end
  end

  def by_check(results)
    Plurimath::Autoformalization::Alignment::CHECK_NAMES.to_h do |name|
      statuses = results.map { |result| result["checks"][name] }
      [name, {
        "pass" => statuses.count("pass"),
        "fail" => statuses.count("fail"),
        "skipped" => statuses.count("skipped"),
      }]
    end
  end

  def difference_counts(results)
    counts = Hash.new(0)
    results.each do |result|
      result["differences"].each { |code| counts[code] += 1 }
    end
    counts.sort.to_h
  end

  def public_result(result)
    {
      "id" => result["id"],
      "kind" => result["kind"],
      "status" => result["status"],
      "expected_status" => result["expected_status"],
      "status_match" => result["status_match"],
      "diagnostics_match" => result["diagnostics_match"],
      "checks_match" => result["checks_match"],
      "normalization_ok" => result["normalization_ok"],
      "diagnostic_codes" => result["diagnostic_codes"],
      "differences" => result["differences"],
    }
  end

  def rate(count, total)
    return 0.0 if total.zero?

    (count.to_f / total).round(4)
  end

  def display_path(path)
    absolute = File.expand_path(path)
    return absolute.delete_prefix("#{REPO_ROOT}/") if absolute.start_with?("#{REPO_ROOT}/")

    absolute
  end

  def text_report(summary)
    [
      "Autoformalization corpus report: #{summary['corpus']}",
      "",
      "cases: #{summary['cases']}",
      count_line("normalization success",
                 count_for(summary, "informal_normalization", "pass"),
                 summary["cases"], summary["normalization_success_rate"]),
      count_line("expectation matches",
                 summary["expectation_match"]["matched"], summary["cases"],
                 summary["expectation_match"]["rate"]),
      "",
      *section("status", status_lines(summary)),
      "",
      *section("by kind", kind_lines(summary)),
      "",
      *section("checks (pass/fail/skipped)", check_lines(summary)),
      "",
      *section("difference codes", difference_lines(summary)),
    ].join("\n")
  end

  def count_line(label, count, total, rate)
    "#{label}: #{count}/#{total} (#{percentage(rate)}%)"
  end

  def percentage(rate)
    (rate * 100).round(1)
  end

  def section(title, lines)
    ["#{title}:", *lines]
  end

  def status_lines(summary)
    STATUSES.map do |status|
      "  #{status.ljust(12)} " \
        "#{summary['status_counts'][status].to_s.rjust(2)}/" \
        "#{summary['cases']} (#{percentage(summary['status_rates'][status])}%)"
    end
  end

  def kind_lines(summary)
    summary["by_kind"].map do |kind, data|
      counts = data["status_counts"]
      "  #{kind.ljust(12)} #{data['cases'].to_s.rjust(2)} cases: " \
        "aligned=#{counts['aligned']} misaligned=#{counts['misaligned']} " \
        "unparseable=#{counts['unparseable']} " \
        "unsupported=#{counts['unsupported']} " \
        "(aligned #{percentage(data['aligned_rate'])}%)"
    end
  end

  def check_lines(summary)
    summary["checks"].map do |name, counts|
      "  #{name.ljust(24)} #{counts['pass'].to_s.rjust(3)}/" \
        "#{counts['fail'].to_s.rjust(3)}/#{counts['skipped'].to_s.rjust(3)}"
    end
  end

  def difference_lines(summary)
    return ["  (none)"] if summary["difference_counts"].empty?

    summary["difference_counts"].map do |code, count|
      "  #{code.ljust(40)} #{count}"
    end
  end

  def count_for(summary, check_name, status)
    summary["checks"].fetch(check_name).fetch(status)
  end

  def canonical_json(value)
    ordered = lambda do |item|
      case item
      when Hash
        item.keys.sort.to_h { |key| [key, ordered.call(item[key])] }
      when Array then item.map { |child| ordered.call(child) }
      else item
      end
    end
    JSON.generate(ordered.call(value))
  end
end

if $PROGRAM_NAME == __FILE__
  exit AutoformalizationReport.run(ARGV)
end
