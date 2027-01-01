# frozen_string_literal: true

require "spec_helper"

# A worker Ractor that never returns must fail the example, not hang the
# job: one held the Windows CI job to its 6-hour limit (on Windows before
# Ruby 4.1 a worker that triggers GC deadlocks the Ractor scheduler, Ruby
# Bug #21537; those rubies skip the worker examples, see
# skip_without_ractor_workers). The bound keeps any future hang to the
# example, and a stuck Ractor can keep the VM alive at exit, so the
# process terminates hard once the report is out.
module WorkerRactorWait
  TIMEOUT = 60

  class << self
    attr_accessor :stuck
  end

  at_exit do
    $stdout.flush
    $stderr.flush
    Process.exit!(1) if stuck
  end
end

# The notations the worker-Ractor examples parse and render.
module RactorSpecNotations
  NOTATIONS = {
    asciimath: ["x^2 + sqrt(y)", :asciimath],
    latex: ['\frac{a}{b} + \alpha', :latex],
    unicode: ["x^2+1", :unicode],
    mathml: [
      '<math xmlns="http://www.w3.org/1998/Math/MathML"><mfrac><mi>a</mi><mi>b</mi></mfrac></math>',
      :mathml,
    ],
    omml: [
      '<m:oMath xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"><m:f><m:num><m:r><m:t>a</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r></m:den></m:f></m:oMath>',
      :omml,
    ],
    html: ["&#x3b1;", :html],
    unitsml: ["m*s^-2", :unitsml],
    openmath: [
      '<OMOBJ xmlns="http://www.openmath.org/OpenMath" version="2.0"><OMA><OMS cd="arith1" name="plus"/><OMI>1</OMI><OMI>2</OMI></OMA></OMOBJ>',
      :openmath,
    ],
    content_mathml: [
      '<math xmlns="http://www.w3.org/1998/Math/MathML"><apply><plus/><cn>1</cn><cn>2</cn></apply></math>',
      :content_mathml,
    ],
    pma: ["ustd(1.230, 0.004)", :pma],
    typst: ["sum_(i=1)^n i + sqrt(x)", :typst],
  }.freeze
end

RSpec.describe "Ractor safety" do # rubocop:disable RSpec/DescribeClass
  def ractor_value(ractor, label = nil)
    return ractor.take unless ractor.respond_to?(:value)

    waiter = Thread.new { ractor.value }
    unless waiter.join(WorkerRactorWait::TIMEOUT)
      WorkerRactorWait.stuck = true
      where = label ? " (#{label})" : ""
      raise "worker Ractor did not finish within " \
            "#{WorkerRactorWait::TIMEOUT}s#{where}"
    end
    waiter.value
  end

  def writers(formula)
    [
      formula.to_mathml,
      formula.to_latex,
      formula.to_asciimath,
      formula.to_unicodemath,
      formula.to_omml,
      formula.to_html,
      formula.to_openmath,
      formula.to_content_mathml,
      formula.to_typst,
    ]
  rescue StandardError => e
    [:error, e.class.name, e.message]
  end

  let(:notations) { RactorSpecNotations::NOTATIONS }

  before do
    skip_without_ractor_workers
    # A worker that timed out is still alive; the VM's Ractor scheduler
    # barrier deadlocks when another Ractor starts beside it (seen on
    # macOS: the next worker's module include waited in the barrier while
    # the main thread waited in a blocking read). No more workers then.
    skip "a previous worker Ractor timed out; not spawning more" if WorkerRactorWait.stuck
  end

  it "runs a worker Ractor" do
    expect(ractor_value(Ractor.new { 1 + 1 }, :trivial)).to eq(2)
  end

  it "requires an already loaded library in a worker Ractor" do
    Plurimath::Math.parse("x", :asciimath)
    actual = ractor_value(Ractor.new do
      require "amath"
      :ok
    end, :require)
    expect(actual).to eq(:ok)
  end

  # One example per notation: the main Ractor parses it and then a worker
  # does the same. A worker that does not return fails its own example,
  # naming the notation whose processing wedges worker Ractors.
  RactorSpecNotations::NOTATIONS.each do |name, (text, type)|
    it "renders #{name} like the main Ractor in a worker Ractor" do
      expected = writers(Plurimath::Math.parse(text, type))

      actual = ractor_value(Ractor.new(text, type) do |input, notation|
        formula = Plurimath::Math.parse(input, notation)
        [
          formula.to_mathml,
          formula.to_latex,
          formula.to_asciimath,
          formula.to_unicodemath,
          formula.to_omml,
          formula.to_html,
          formula.to_openmath,
          formula.to_content_mathml,
          formula.to_typst,
        ]
      rescue StandardError => e
        [:error, e.class.name, e.message]
      end, name)

      expect(actual).to eq(expected)
    end
  end

  it "runs independent workers concurrently" do
    cases = notations.slice(:asciimath, :latex, :unicode, :pma)
    ractors = cases.map do |_name, (text, type)|
      Ractor.new(text, type) do |input, notation|
        formula = Plurimath::Math.parse(input, notation)
        [formula.to_mathml, formula.to_latex, formula.to_asciimath]
      end
    end
    expected = cases.values.map do |text, type|
      formula = Plurimath::Math.parse(text, type)
      [formula.to_mathml, formula.to_latex, formula.to_asciimath]
    end

    expect(ractors.map { |ractor| ractor_value(ractor) }).to eq(expected)
  end

  it "isolates configuration between the main Ractor and workers" do
    previous_locale = Plurimath.configuration.locale
    Plurimath.configuration.locale = nil
    expected_french = Plurimath::Math.parse("1,2", :asciimath, locale: :fr).to_mathml

    result = ractor_value(Ractor.new do
      option = Plurimath::Math.parse("1,2", :asciimath, locale: :fr).to_mathml
      Plurimath.configure { |config| config.locale = :fr }
      configured = Plurimath::Math.parse("1,2", :asciimath).to_mathml
      Plurimath.configuration.locale = nil
      [option, configured, Plurimath.configuration.locale]
    end)

    expect(result[0]).to eq(expected_french)
    expect(result[1]).to eq(expected_french)
    expect(result[2]).to be_nil
    expect(Plurimath.configuration.locale).to be_nil
  ensure
    Plurimath.configuration.locale = previous_locale
  end

  it "formats numbers and applies formatters in a worker Ractor" do
    number = "1234567.891"
    expected_number = Plurimath::NumberFormatter.new(:de).localized_number(number)
    expected_formatted = Plurimath::Math.parse(number, :asciimath).to_asciimath(
      formatter: Plurimath::Formatter::Standard.new(locale: :de),
    )

    actual = ractor_value(Ractor.new(number) do |value|
      [
        Plurimath::NumberFormatter.new(:de).localized_number(value),
        Plurimath::Math.parse(value, :asciimath).to_asciimath(
          formatter: Plurimath::Formatter::Standard.new(locale: :de),
        ),
      ]
    end)

    expect(actual).to eq([expected_number, expected_formatted])
  end

  it "matches main-Ractor formatting for every supported locale" do
    number = "1234567.891"
    locales = Plurimath::Formatter::SupportedLocales::LOCALES.keys
    expected = locales.to_h do |locale|
      [locale, Plurimath::NumberFormatter.new(locale).localized_number(number)]
    end

    actual = ractor_value(Ractor.new(number, locales) do |value, keys|
      keys.to_h do |locale|
        [locale, Plurimath::NumberFormatter.new(locale).localized_number(value)]
      end
    end)

    expect(actual).to eq(expected)
  end

  it "warms the parser stack for workers" do
    expect(Plurimath.warm_for_ractors!).to be(Plurimath)
    result = ractor_value(Ractor.new do
      Plurimath::Math.parse("x^2+1", :latex).to_mathml
    end)
    expect(result).to include("<msup>")
  end

  it "inherits main configuration in worker Ractors" do
    previous_locale = Plurimath.configuration.locale
    Plurimath.configuration.locale = :fr

    actual = ractor_value(Ractor.new { Plurimath.configuration.locale })

    expect(actual).to be(:fr)
  ensure
    Plurimath.configuration.locale = previous_locale
  end

  it "reads the formatter and notation tables in a worker Ractor" do
    number = "1234567.891"
    expected = [
      Plurimath::NumberFormatter.new(:en, authority: "itu").localized_number(number),
      Plurimath::Math.parse("⅓", :unicode).to_mathml,
      Plurimath::Math::Core::NODE_CLASS_MAP["Plurimath::Math::Function::Sin"],
    ]
    tables = [
      Plurimath::Formatter::Numbers::Authorities::DATA,
      Plurimath::Formatter::Numbers::Base::DIGIT_VALUE,
      Plurimath::UnicodeMath::Constants::UNICODE_FRACTIONS,
      Plurimath::Mathml::UncertaintyMarker::ARGUMENT_FIELDS,
      Plurimath::Utility::IntentEncoding::INTENT_TEXT_NODES,
      Plurimath::Utility::IntentEncoding::SUB_TAGS,
      Plurimath::Utility::IntentEncoding::SUP_TAGS,
      Plurimath::Math::SymbolIndex::FILES,
      Plurimath::Math::SymbolIndex::SYMBOLS,
      Plurimath::Math::SymbolIndex::INPUTS,
    ]

    actual = ractor_value(Ractor.new(number) do |value|
      [
        Plurimath::NumberFormatter.new(:en, authority: "itu").localized_number(value),
        Plurimath::Math.parse("⅓", :unicode).to_mathml,
        Plurimath::Math::Core::NODE_CLASS_MAP["Plurimath::Math::Function::Sin"],
        [
          Plurimath::Formatter::Numbers::Authorities::DATA,
          Plurimath::Formatter::Numbers::Base::DIGIT_VALUE,
          Plurimath::UnicodeMath::Constants::UNICODE_FRACTIONS,
          Plurimath::Mathml::UncertaintyMarker::ARGUMENT_FIELDS,
          Plurimath::Utility::IntentEncoding::INTENT_TEXT_NODES,
          Plurimath::Utility::IntentEncoding::SUB_TAGS,
          Plurimath::Utility::IntentEncoding::SUP_TAGS,
          Plurimath::Math::SymbolIndex::FILES,
          Plurimath::Math::SymbolIndex::SYMBOLS,
          Plurimath::Math::SymbolIndex::INPUTS,
        ].map { |table| Ractor.shareable?(table) },
      ]
    end)

    expect(actual).to eq([*expected, Array.new(tables.size, true)])
  end

  it "reads the node metadata tables in a worker Ractor" do
    skip "Module#const_added is required" unless Module.private_method_defined?(:const_added)

    Plurimath::Math::Symbols::Ltcc
    Plurimath::Math::Function::Color
    Plurimath::Catalog.classes
    expected = [
      Plurimath::Math::Symbols::Ltcc::INPUT[:latex],
      Plurimath::Math::Function::Sin.example_formula.to_latex,
      Plurimath::Math::Function::Color::CATALOG_FORMAT_LIMITATIONS,
      Plurimath::Catalog.classes.size,
    ]

    actual = ractor_value(Ractor.new do
      [
        Plurimath::Math::Symbols::Ltcc::INPUT[:latex],
        Plurimath::Math::Function::Sin.example_formula.to_latex,
        Plurimath::Math::Function::Color::CATALOG_FORMAT_LIMITATIONS,
        Plurimath::Catalog.classes.size,
      ]
    end)

    expect(actual).to eq(expected)
  end

  it "round-trips a formula through a hash in a worker Ractor" do
    formula = Plurimath::Math.parse("\\frac{a}{b} + \\alpha", :latex)
    expected = Plurimath::Math::Formula.from_hash(formula.to_hash).to_latex

    actual = ractor_value(Ractor.new do
      hash = Plurimath::Math.parse("\\frac{a}{b} + \\alpha", :latex).to_hash
      Plurimath::Math::Formula.from_hash(hash).to_latex
    end)

    expect(actual).to eq(expected)
  end

  it "keeps deprecation state on the worker Context" do
    Plurimath::Deprecation.clear!

    actual = ractor_value(Ractor.new do
      Plurimath::Deprecation.warn(feature: "ractor.worker")
      [Plurimath::Deprecation.behavior, Plurimath::Deprecation.notices.map(&:feature)]
    end)

    expect(actual).to eq([:collect, ["ractor.worker"]])
    expect(Plurimath::Deprecation.notices).to be_empty
  end

  it "keeps the AsciiMath parse cache on the worker Context" do
    Plurimath::Math.parse("x^2 + sqrt(y)", :asciimath)
    main_cache = Plurimath::Context.current.runtime.derived(
      Plurimath::Asciimath::ParseCache,
    ) { Plurimath::Asciimath::ParseCache.new }
    before_size = main_cache.size

    actual = ractor_value(Ractor.new do
      first = Plurimath::Math.parse("x^2 + sqrt(y)", :asciimath)
      second = Plurimath::Math.parse("x^2 + sqrt(y)", :asciimath)
      cache = Plurimath::Context.current.runtime.derived(
        Plurimath::Asciimath::ParseCache,
      ) { Plurimath::Asciimath::ParseCache.new }
      [first.to_mathml, second.to_mathml, cache.size]
    end, :asciimath_parse_cache)

    expect(actual[0]).to eq(actual[1])
    expect(actual[2]).to eq(1)
    expect(main_cache.size).to eq(before_size)
  end

  it "publishes the deprecation behavior to worker Ractors" do
    previous = Plurimath::Deprecation.behavior
    Plurimath::Deprecation.behavior = :raise

    actual = ractor_value(Ractor.new do
      Plurimath::Deprecation.warn(feature: "ractor.raise")
    rescue Plurimath::DeprecationError => e
      [Plurimath::Deprecation.behavior, e.feature]
    end)

    expect(actual).to eq([:raise, "ractor.raise"])
  ensure
    Plurimath::Deprecation.behavior = previous
  end
end
