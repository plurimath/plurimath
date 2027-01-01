# frozen_string_literal: true

# Word package round trip for OMML (plurimath#841).
#
#   bundle exec ruby scripts/omml_word_roundtrip.rb
#       Self-check: pack the corpus into a .docx, unpack it, parse the
#       document part strictly, extract every equation, report namespace
#       violations and whether reading the equation back returns the input's
#       formula.
#
#   bundle exec ruby scripts/omml_word_roundtrip.rb --write PATH.docx
#       Write the corpus package for opening in Word or LibreOffice.
#
#   bundle exec ruby scripts/omml_word_roundtrip.rb --read PATH.docx
#       Read any .docx (one saved by Word included): extract its equations,
#       strict-parse each, and print the formula Plurimath reads from it.
#
#   --corpus PATH   use another corpus file (default
#                   spec/fixtures/omml/word_roundtrip.yml).

require "optparse"
require "yaml"
require "plurimath"

module OmmlWordRoundtrip
  DEFAULT_CORPUS = File.expand_path("../spec/fixtures/omml/word_roundtrip.yml",
                                    __dir__)
  SCHEMA = "plurimath-omml/word-roundtrip/1"

  module_function

  def run(argv)
    options = { corpus: DEFAULT_CORPUS }
    parser = OptionParser.new do |opts|
      opts.banner = "Usage: #{$PROGRAM_NAME} [--write PATH.docx | --read PATH.docx] [--corpus PATH]"
      opts.on("--write PATH") { |path| options[:write] = path }
      opts.on("--read PATH") { |path| options[:read] = path }
      opts.on("--corpus PATH") { |path| options[:corpus] = path }
    end
    parser.parse!(argv)

    return read_package(options[:read]) if options[:read]
    return write_package(options[:write], load_corpus(options[:corpus])) if options[:write]

    check(load_corpus(options[:corpus]))
  end

  def load_corpus(path)
    data = YAML.safe_load_file(path, aliases: false)
    unless data.is_a?(Hash) && data["schema"] == SCHEMA
      raise ArgumentError, "#{path}: schema is not #{SCHEMA}"
    end

    data.fetch("cases")
  end

  def entries_for(cases)
    cases.map do |kase|
      formula = Plurimath::Math.parse(kase.fetch("input").dup,
                                      kase.fetch("format").to_sym)
      omml = Plurimath::Omml::WordHarness.omml_for(formula,
                                                   inline: kase["inline"] == true)
      { "omml" => omml, "label" => kase.fetch("id") }
    end
  end

  def write_package(path, cases)
    bytes = Plurimath::Omml::WordHarness.build_docx(entries_for(cases))
    File.binwrite(path, bytes)
    puts "wrote #{path} (#{cases.length} equations, #{bytes.bytesize} bytes)"
  end

  def read_package(path)
    harness = Plurimath::Omml::WordHarness
    parts = harness.unpack(File.binread(path))
    xml = parts.fetch(harness::DOCUMENT_PART)
    equations = harness.extract_equations(xml)
    puts "#{path}: #{parts.keys.sort.join(', ')}"
    puts "#{equations.length} equations in #{harness::DOCUMENT_PART}"
    failures = 0
    equations.each_with_index do |equation, index|
      violations = harness.namespace_violations(equation.fetch("xml"))
      failures += violations.length
      formula = Plurimath::Math.parse(equation.fetch("xml").dup, :omml)
      puts "#{index + 1}. #{equation.fetch('root')} (#{equation.fetch('xml').bytesize} bytes) " \
           "namespaces: #{violations.empty? ? 'ok' : violations.join('; ')}"
      puts "   asciimath: #{render(formula, :to_asciimath)}"
      puts "   latex:     #{render(formula, :to_latex)}"
    end
    exit(failures.zero? ? 0 : 1)
  end

  # A formula read from the package may hold a construct the requested
  # notation cannot write (an m:borderBox reads as Menclose longdiv, which
  # has no AsciiMath); print the refusal rather than failing the read.
  def render(formula, method)
    formula.public_send(method).inspect
  rescue Plurimath::Error => e
    "(#{e.class}: refused)"
  end

  def check(cases)
    harness = Plurimath::Omml::WordHarness
    result = harness.round_trip(entries_for(cases))
    failures = []
    puts "package: #{result.fetch('package').bytesize} bytes, parts " \
         "#{result.fetch('parts').keys.sort.join(', ')}"
    cases.zip(result.fetch("equations")).each do |kase, equation|
      original = Plurimath::Math.parse(kase.fetch("input").dup,
                                       kase.fetch("format").to_sym)
      violations = equation.fetch("namespace_violations")
      lossless = original == equation.fetch("formula")
      expected = kase["roundtrip"]
      status = if violations.any? then "namespace violation"
               elsif expected == "lossless" && !lossless then "expected lossless"
               elsif expected == "lossy" && lossless then "expected lossy"
               end
      failures << "#{kase.fetch('id')}: #{status}" if status
      puts format("%-20<id>s %-9<root>s %-10<rt>s %<violations>s",
                  id: kase.fetch("id"),
                  root: equation.fetch("root"),
                  rt: lossless ? "lossless" : "lossy",
                  violations: violations.empty? ? "" : violations.join("; "))
    end
    puts "#{cases.length} equations checked, #{failures.length} failures"
    failures.each { |failure| warn failure }
    exit(failures.empty? ? 0 : 1)
  end
end

OmmlWordRoundtrip.run(ARGV) if $PROGRAM_NAME == __FILE__
