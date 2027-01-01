# frozen_string_literal: true

# AsciiMath parse benchmark (plurimath#884).
#
#   bundle exec ruby scripts/benchmark_asciimath.rb [--samples N] [--repeats N]
#
# Measures Plurimath::Math.parse(text, :asciimath) in process CPU time
# (CLOCK_PROCESS_CPUTIME_ID) per expression over a fixed set of common
# formulas, in three workloads:
#
#   unique     each formula once, with the parsed-document cache off (the
#              cost of a grammar run) and on (the cost when every formula
#              misses the cache and is stored)
#   warm       each formula once, cache on, after a first pass: every call
#              is a cache hit
#   repeated   the formula list repeated --repeats times in sequence, the
#              way a stem-heavy standard repeats formulas, cache off and on
#
# CPU time is used because wall time on a shared machine includes time
# descheduled by other processes. Each sample runs in a fresh Context, so a
# sample starts with an empty cache.

require "optparse"
require "open3"
require "plurimath"
require "amath"

module AsciimathBenchmark
  STEMS = [
    "p", "G_1", "G_2", "x", "a", "b", "c", "x^2", "x^3", "x^(n+1)",
    "a/b", "(a+b)/c", "frac(a)(b)", "sqrt(x)", "root(3)(x)",
    "sum_(i=1)^n i", "x_i", "a_(i,j)", "alpha", "beta", "gamma",
    "Delta", "mu", "Omega", "a<=b", "a!=b", "a~~b", "a=>b", "a->b", "a:=b",
    "sin(x)", "cos(theta)", "tan(phi)", "log(x)", "ln(x)", "exp(x)",
    "lim_(x->0) f(x)", "(a+b)^2 = a^2 + 2ab + b^2",
    "[a,b;c,d]", "((a,b),(c,d))", "int_0^1 x^2 dx", "oint_C f(z) dz",
    "bar(x)", "hat(x)", "vec(v)", "dot(x)", "ddot(x)", "abs(x)", "norm(x)",
    '"hello"', "text(abc)", "color(red)(x)", "bb(R)", "cc(A)", "fr(A)",
    "sf(S)", "tt(T)", "a+b-c*d/e", "a_1+a_2+...+a_n",
    "(n; k) = n!/(k!(n-k))", "ubrace(a+b+c)_\"terms\"",
    "E = mc^2", "F = G (m_1 m_2)/r^2", "M = [[a, b], [c, d]]",
    "1/2 + 1/3 + 1/6 = 1", "x_1, x_2, ..., x_n",
    "sqrt(x^2 + y^2) <= abs(x) + abs(y)", "e^(i pi) + 1 = 0",
    "n! = prod_(k=1)^n k", "p(x) = sum_(i=0)^n a_i x^i",
    "y = a x^2 + b x + c", "1 \"m\" = 100 \"cm\""
  ].freeze
  CPU = Process::CLOCK_PROCESS_CPUTIME_ID

  module_function

  def run(argv)
    options = { samples: 5, repeats: 3 }
    OptionParser.new do |opts|
      opts.on("--samples N", Integer) { |value| options[:samples] = value }
      opts.on("--repeats N", Integer) { |value| options[:repeats] = value }
    end.parse!(argv)

    stems = STEMS.select { |text| parses?(text) }
    capacity = [stems.size, 1].max
    options[:samples].times { parse_all(stems, 0) }

    samples = Array.new(options[:samples]) do
      {
        unique_off: measure(stems, 0),
        unique_on: measure(stems, capacity),
        warm: measure_warm(stems, capacity),
        repeated_off: measure(stems * options[:repeats], 0),
        repeated_on: measure(stems * options[:repeats], capacity),
      }
    end

    report(stems, options, samples)
  end

  def parses?(text)
    parse_all([text], 0)
    true
  rescue StandardError
    false
  end

  # The CPU milliseconds per parsed expression over +calls+, with the cache
  # capacity set to +cache_size+ in a fresh Context.
  def measure(calls, cache_size)
    context = fresh_context(cache_size)
    start = Process.clock_gettime(CPU)
    parse_all(calls, cache_size, context)
    elapsed = Process.clock_gettime(CPU) - start
    elapsed * 1000 / calls.size
  end

  # The cost per expression when every expression is already cached.
  def measure_warm(stems, capacity)
    context = fresh_context(capacity)
    parse_all(stems, capacity, context)
    start = Process.clock_gettime(CPU)
    parse_all(stems, capacity, context)
    elapsed = Process.clock_gettime(CPU) - start
    elapsed * 1000 / stems.size
  end

  def parse_all(texts, cache_size, context = fresh_context(cache_size))
    Plurimath::Context.with(context) do
      texts.each { |text| Plurimath::Math.parse(text, :asciimath) }
    end
  end

  def fresh_context(cache_size)
    Plurimath::Context.new(
      Plurimath::Configuration.new(asciimath_cache_size: cache_size),
    )
  end

  def load_average
    if File.readable?("/proc/loadavg")
      File.read("/proc/loadavg").split.first(3)
    elsif RUBY_PLATFORM.include?("darwin")
      out, status = Open3.capture2("sysctl", "-n", "vm.loadavg")
      status.success? ? out.scan(/\d+\.\d+/).first(3) : []
    else
      []
    end
  rescue StandardError
    []
  end

  def median(values)
    sorted = values.sort
    mid = sorted.length / 2
    sorted.length.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0
  end

  def report(stems, options, samples)
    metrics = samples.first.keys
    medians = metrics.to_h { |key| [key, median(samples.map { |s| s[key] })] }

    puts "AsciiMath parse benchmark: plurimath #{Plurimath::VERSION}, " \
         "amath #{Amath::VERSION}, Ruby #{RUBY_VERSION}"
    puts "stems: #{stems.length}, repeats: #{options[:repeats]}, " \
         "samples: #{options[:samples]}, cpu: CLOCK_PROCESS_CPUTIME_ID"
    puts "load average: #{load_average.join(' ')}"
    puts "median CPU ms/expression:"
    puts "  unique,   cache off: #{format('%.3f', medians[:unique_off])}"
    puts "  unique,   cache on:  #{format('%.3f', medians[:unique_on])}"
    puts "  warm,     cache on:  #{format('%.3f', medians[:warm])}"
    puts "  repeated, cache off: #{format('%.3f', medians[:repeated_off])}"
    puts "  repeated, cache on:  #{format('%.3f', medians[:repeated_on])}"
    puts "  repeated speedup:    #{format('%.2f', medians[:repeated_off] / medians[:repeated_on])}x"
    puts "  warm vs unique off:  #{format('%.2f', medians[:unique_off] / medians[:warm])}x"
  end
end

AsciimathBenchmark.run(ARGV) if $PROGRAM_NAME == __FILE__
