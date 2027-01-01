# frozen_string_literal: true

# OMML writer benchmark (plurimath#841).
#
#   bundle exec ruby scripts/benchmark_omml_writer.rb [--iterations N] [--warmup N]
#
# Parses a fixed set of formulas once, then measures Formula#to_omml over
# them: wall time and process CPU time per call, bytes written, allocated
# objects and GC time. The inputs are a mixed corpus of the common
# constructs (n-ary operators, fractions, roots, matrices, equation arrays,
# limits, functions). Parsing is excluded from the measurement: only the
# writer is timed.
#
# Process CPU time is reported beside wall time so two runs compare fairly
# on a shared machine, where wall time includes time descheduled by other
# processes.

require "optparse"
require "plurimath"
require "moxml"

module OmmlWriterBenchmark
  CORPUS = [
    ["sum_(i=1)^n (i^2 + 1)/(i + 1)", :asciimath],
    ["int_0^1 (x^2 + 2x + 1)/(sqrt(x) + 1) dx", :asciimath],
    ["[[a, b, c], [d, e, f], [g, h, i]]", :asciimath],
    ["lim_(x->0) (sin(x) - x)/(x^3)", :asciimath],
    ['\begin{pmatrix} a + b \\ c + d \\ e + f \end{pmatrix}', :latex],
    ["sum_(i=1)^(10) sum_(j=1)^(10) (i*j + sqrt(i^2 + j^2))/(i + j + 1)", :asciimath],
    ["(a + b)^n = sum_(k=0)^n binom(n)(k) a^(n-k) b^k", :asciimath],
    ['\frac{\partial^2 u}{\partial x^2} + \frac{\partial^2 u}{\partial y^2} = 0', :latex],
  ].freeze
  WALL = Process::CLOCK_MONOTONIC
  CPU = Process::CLOCK_PROCESS_CPUTIME_ID

  module_function

  def run(argv)
    options = { iterations: 10, warmup: 2 }
    OptionParser.new do |opts|
      opts.on("--iterations N", Integer) { |value| options[:iterations] = value }
      opts.on("--warmup N", Integer) { |value| options[:warmup] = value }
    end.parse!(argv)

    formulas = CORPUS.map do |text, format|
      Plurimath::Math.parse(text.dup, format)
    end

    options[:warmup].times { formulas.each(&:to_omml) }
    GC.start
    GC.start

    start_allocations = GC.stat(:total_allocated_objects)
    start_gc = GC.stat(:time)
    start_wall = Process.clock_gettime(WALL)
    start_cpu = Process.clock_gettime(CPU)
    bytes = 0
    options[:iterations].times do
      formulas.each { |formula| bytes += formula.to_omml.bytesize }
    end
    wall = Process.clock_gettime(WALL) - start_wall
    cpu = Process.clock_gettime(CPU) - start_cpu
    calls = options[:iterations] * formulas.length
    used_allocations = GC.stat(:total_allocated_objects) - start_allocations
    used_gc = GC.stat(:time) - start_gc

    puts "OMML writer benchmark: plurimath #{Plurimath::VERSION}, Ruby #{RUBY_VERSION}, " \
         "Moxml adapter #{Moxml::Config.default.adapter_name}"
    puts "formulas: #{formulas.length}, iterations: #{options[:iterations]}, calls: #{calls}"
    puts "wall: #{wall.round(3)} s, mean #{(wall / calls * 1000).round(3)} ms/call, " \
         "throughput #{(calls / wall).round(1)} calls/s"
    puts "cpu:  #{cpu.round(3)} s, mean #{(cpu / calls * 1000).round(3)} ms/call"
    puts "output: #{(bytes / calls).round} bytes/call"
    puts "allocations: #{(used_allocations / calls).round} objects/call"
    puts "gc: #{used_gc} ms"
  end
end

OmmlWriterBenchmark.run(ARGV) if $PROGRAM_NAME == __FILE__
