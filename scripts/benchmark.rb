# frozen_string_literal: true

# Measures per-notation warm!, parse and render timings and compares them with
# a recorded baseline. A regression budget check gates the numbers.
#
# Usage:
#   bundle exec ruby scripts/benchmark.rb [--samples N] [--iterations N]
#     [--types a,b,c] [--output FILE]
#
#   bundle exec ruby scripts/benchmark.rb --check --baseline FILE
#     [--budget-multiplier X] [--budget-floor-ms MS] [--samples N]
#     [--iterations N] [--types a,b,c] [--output FILE]
#
#   --samples N            cold processes per notation (default 1).
#   --iterations N         parse and render repetitions per process (default 3).
#   --types a,b,c          notations to measure (default: every notation in
#                          Plurimath::Math::VALID_TYPES, sorted).
#   --output FILE          write the JSON report to FILE instead of stdout.
#   --baseline FILE        compare with the baseline recorded in FILE
#                          (scripts/benchmark_baseline.json).
#   --check                exit 1 when a measured median is over its limit.
#                          Requires --baseline.
#   --budget-multiplier X  limit = baseline * X + floor (default 3.0).
#   --budget-floor-ms MS   limit = baseline * X + MS (default 500.0).
#
# Each measurement runs in a process forked from a parent that has only
# `require "plurimath"`d, so every sample starts from the same clean
# post-require state. The child measures, for one notation:
#
#   warm_ms   Plurimath.warm!(types: [notation]) from the post-require state
#   parse_ms  median of --iterations Plurimath::Math.parse calls on the
#             notation's Plurimath::Math::WARM_SAMPLES input
#   render_ms median of --iterations Formula#to_mathml calls on the parsed
#             formula (the common MathML rendering target)
#
# Where Process.fork is unavailable the child is a fresh Ruby process, which
# also pays `require "plurimath"` before its warm! measurement.
#
# The report is JSON with sorted keys. Time values vary between runs; the
# load average at measurement is recorded in the report so a slow reading can
# be read in context. The baseline records the same shape. The gate uses the
# time allowance of scripts/measure_require.rb: baseline * 3 + 500 ms, because
# a shared runner's wall time varies about twofold between runs and much more
# under heavy load. A change that intentionally costs more updates the
# baseline in the same pull request, which makes the growth visible in review.
#
# Exit status: 0 on success; 1 when a gate check fails (with --check) or a
# measurement fails; 2 on a usage error or an unreadable baseline.

require "json"
require "open3"
require "optparse"
require "rbconfig"
require "etc"

module NotationBenchmark
  SCHEMA = "plurimath-perf/benchmark/1"
  ROOT = File.expand_path("..", __dir__)
  LIB = File.join(ROOT, "lib")
  METRICS = %w[warm_ms parse_ms render_ms].freeze
  GEMS = %w[amath latexmath umath lutaml mml omml parsanol].freeze

  class UsageError < StandardError; end
  class MeasurementError < StandardError; end

  module_function

  def parse_options(argv)
    options = {
      samples: 1, iterations: 3, types: nil, output: nil, baseline: nil,
      check: false, multiplier: 3.0, floor: 500.0
    }
    OptionParser.new do |opts|
      opts.on("--samples N", Integer) { |v| options[:samples] = v }
      opts.on("--iterations N", Integer) { |v| options[:iterations] = v }
      opts.on("--types LIST") { |v| options[:types] = v.split(",").map(&:strip) }
      opts.on("--output FILE") { |v| options[:output] = v }
      opts.on("--baseline FILE") { |v| options[:baseline] = v }
      opts.on("--check") { options[:check] = true }
      opts.on("--budget-multiplier X", Float) { |v| options[:multiplier] = v }
      opts.on("--budget-floor-ms MS", Float) { |v| options[:floor] = v }
    end.parse!(argv)
    validate_options(options)
    options
  rescue OptionParser::ParseError => e
    raise UsageError, e.message
  end

  def validate_options(options)
    raise UsageError, "--samples must be >= 1" if options[:samples] < 1
    raise UsageError, "--iterations must be >= 1" if options[:iterations] < 1
    raise UsageError, "--check needs --baseline" if options[:check] && !options[:baseline]
    raise UsageError, "--budget-multiplier must be positive" unless options[:multiplier].positive?
  end

  # Runs inside the forked or spawned child. Measures one notation and
  # returns a plain Hash.
  def measure(type, iterations)
    type = type.to_sym
    sample = Plurimath::Math::WARM_SAMPLES.fetch(type)
    warm_ms = time_ms { Plurimath.warm!(types: [type]) }
    formula = nil
    parse_times = Array.new(iterations) do
      time_ms { formula = Plurimath::Math.parse(sample, type) }
    end
    render_times = Array.new(iterations) do
      time_ms { formula.to_mathml }
    end
    {
      "warm_ms" => warm_ms,
      "parse_ms" => median(parse_times),
      "render_ms" => median(render_times),
    }
  rescue StandardError => e
    raise MeasurementError, "#{type}: #{e.class}: #{e.message.lines.first.to_s.strip}"
  end

  def time_ms
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round(2)
  end

  def median(values)
    sorted = values.sort
    mid = sorted.size / 2
    sorted.size.odd? ? sorted[mid] : ((sorted[mid - 1] + sorted[mid]) / 2.0).round(2)
  end

  def fork_child(type, iterations)
    reader, writer = IO.pipe
    pid = Process.fork do
      reader.close
      begin
        result = { "measurement" => measure(type, iterations) }
      rescue StandardError => e
        result = { "error" => "#{e.class}: #{e.message}" }
      end
      writer.write(JSON.generate(result))
      writer.close
      exit!(0)
    end
    writer.close
    payload = reader.read
    reader.close
    Process.wait(pid)
    parse_child_payload(type, payload)
  end

  def spawn_child(type, iterations)
    out, err, status = Open3.capture3(RbConfig.ruby, "-I", LIB, "-e", SPAWN_CHILD, ROOT,
                                      type, iterations.to_s, chdir: ROOT)
    raise MeasurementError, "#{type}: child process failed: #{err.strip}" unless status.success?

    parse_child_payload(type, out.lines.last.to_s)
  end

  def parse_child_payload(type, payload)
    result = JSON.parse(payload)
    raise MeasurementError, "#{type}: #{result['error']}" if result.key?("error")

    result.fetch("measurement")
  rescue JSON::ParserError => e
    raise MeasurementError, "#{type}: unreadable measurement: #{e.message}"
  end

  SPAWN_CHILD = <<~'RUBY'
    root, type, iterations = ARGV
    require File.join(root, "lib", "plurimath")
    require File.join(root, "scripts", "benchmark")
    result = begin
      { "measurement" => NotationBenchmark.measure(type, iterations.to_i) }
    rescue StandardError => e
      { "error" => "#{e.class}: #{e.message}" }
    end
    puts JSON.generate(result)
  RUBY

  def measure_notation(type, options)
    runner = Process.respond_to?(:fork) ? :fork_child : :spawn_child
    samples = Array.new(options[:samples]) do
      public_send(runner, type, options[:iterations])
    end
    merged = {}
    METRICS.each do |metric|
      values = samples.map { |sample| sample.fetch(metric) }
      merged[metric] = median(values)
      merged["#{metric}_min"] = values.min
      merged["#{metric}_max"] = values.max
    end
    merged
  end

  def all_types
    Plurimath::Math::VALID_TYPES.keys.map(&:to_s).sort
  end

  def selected_types(options)
    types = options[:types] || all_types
    unknown = types - all_types
    raise UsageError, "unknown notation(s): #{unknown.join(', ')}" unless unknown.empty?

    types.sort
  end

  def load_average
    if File.readable?("/proc/loadavg")
      File.read("/proc/loadavg").split.first(3).map(&:to_f)
    elsif RUBY_PLATFORM.include?("darwin")
      out, status = Open3.capture2("sysctl", "-n", "vm.loadavg")
      status.success? ? out.scan(/\d+\.\d+/).first(3).map(&:to_f) : nil
    end
  rescue StandardError
    nil
  end

  def environment
    {
      "ruby" => RUBY_DESCRIPTION,
      "platform" => RUBY_PLATFORM,
      "processors" => Etc.nprocessors,
      "load_average" => load_average,
      "plurimath_version" => Plurimath::VERSION,
      "gems" => GEMS.filter_map do |name|
        spec = Gem.loaded_specs[name]
        [name, spec.version.to_s] if spec
      end.to_h,
    }
  end

  def source_identity
    commit, = Open3.capture2("git", "-C", ROOT, "rev-parse", "HEAD")
    dirty, = Open3.capture2("git", "-C", ROOT, "status", "--porcelain", "--", "lib",
                            "Gemfile", "plurimath.gemspec")
    { "commit" => ENV["GITHUB_SHA"] || commit.strip, "lib_dirty" => !dirty.strip.empty? }
  rescue SystemCallError
    { "commit" => ENV.fetch("GITHUB_SHA", nil), "lib_dirty" => nil }
  end

  def run(options)
    # Require before any fork so the children share the clean post-require
    # state and each warm! measurement is cold for its notation.
    require_ms = time_ms { require File.join(LIB, "plurimath") }
    types = selected_types(options)
    notations = types.to_h { |type| [type, measure_notation(type, options)] }
    report = {
      "schema" => SCHEMA,
      "samples" => options[:samples],
      "iterations" => options[:iterations],
      "types" => types,
      "isolation" => Process.respond_to?(:fork) ? "fork" : "process",
      "render" => "to_mathml",
      "setup" => { "require_ms" => require_ms },
      "source" => source_identity,
      "environment" => environment,
      "measurements" => { "notations" => notations },
    }
    report = report.merge("gate" => gate(report, load_baseline(options[:baseline]), options)) if options[:check]
    report
  end

  def load_baseline(path)
    data = JSON.parse(File.read(path))
    raise UsageError, "#{path}: not a #{SCHEMA} baseline" unless data["schema"] == SCHEMA

    data
  rescue SystemCallError, JSON::ParserError => e
    raise UsageError, "cannot read baseline #{path}: #{e.message}"
  end

  def gate(report, baseline, options)
    checks = []
    missing = []
    report.fetch("measurements").fetch("notations").each do |type, measured|
      METRICS.each do |metric|
        base = baseline.dig("measurements", "notations", type, metric)
        if base.nil?
          missing << "#{type}.#{metric}"
          next
        end
        limit = ((base * options[:multiplier]) + options[:floor]).round(2)
        value = measured.fetch(metric)
        checks << {
          "name" => "#{type} #{metric}", "value" => value, "baseline" => base,
          "limit" => limit, "ok" => value <= limit
        }
      end
    end
    raise UsageError, "baseline has no measurement for: #{missing.join(', ')}" unless missing.empty?

    {
      "multiplier" => options[:multiplier],
      "floor_ms" => options[:floor],
      "checks" => checks,
      "failed" => checks.count { |check| !check["ok"] },
    }
  end

  def deep_sort(value)
    case value
    when Hash
      value.transform_keys(&:to_s).sort.to_h.transform_values { |item| deep_sort(item) }
    when Array then value.map { |item| deep_sort(item) }
    else value
    end
  end

  def call(argv)
    options = parse_options(argv)
    report = run(options)
    json = "#{JSON.pretty_generate(deep_sort(report))}\n"
    if options[:output]
      File.write(options[:output], json)
    else
      $stdout.write(json)
    end
    return 0 unless options[:check]

    report.fetch("gate").fetch("checks").reject { |check| check["ok"] }.each do |check|
      warn "benchmark: #{check['name']} is #{check['value']} ms, " \
           "limit #{check['limit']} ms (baseline #{check['baseline']} ms)"
    end
    report.fetch("gate").fetch("failed").positive? ? 1 : 0
  rescue UsageError => e
    warn "benchmark: #{e.message}"
    2
  rescue MeasurementError => e
    warn "benchmark: #{e.message}"
    1
  end
end

exit NotationBenchmark.call(ARGV) if $PROGRAM_NAME == __FILE__
