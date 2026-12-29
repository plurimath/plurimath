# frozen_string_literal: true

require "json"
require "open3"
require "rbconfig"
require "tmpdir"

# Load state and grammar compilation are process-global, so the cold-process
# examples run fresh Ruby processes.
RSpec.describe Plurimath, ".warm!" do
  lib = File.expand_path("../../lib", __dir__)

  define_method(:run_ruby) do |code, extra_paths: []|
    includes = extra_paths.map { |path| "-I#{path}" }
    out, err, status = Open3.capture3(
      RbConfig.ruby, "-I#{lib}", *includes, "-e",
      "require \"plurimath\"\n#{code}"
    )
    expect(status).to be_success, err
    out.lines.map(&:chomp)
  end

  it "has a sample for every notation" do
    expect(Plurimath::Math::WARM_SAMPLES.keys)
      .to match_array(Plurimath::Math::VALID_TYPES.keys)
  end

  it "parses every sample and writes it to MathML" do
    Plurimath::Math::WARM_SAMPLES.each do |type, text|
      expect(Plurimath::Math.parse(text, type).to_mathml).to include("<math")
    end
  end

  it "warms the requested notations and returns self" do
    expect(described_class.warm!(types: %i[asciimath latex]))
      .to be(described_class)
    runtime = Plurimath::Context.current.runtime
    expect(runtime.loaded?(:warm_asciimath)).to be(true)
    expect(runtime.loaded?(:warm_latex)).to be(true)
  end

  it "rejects an unknown notation" do
    expect { described_class.warm!(types: %i[asciimath nope]) }
      .to raise_error(Plurimath::InvalidTypeError)
  end

  it "warms every notation in a cold process" do
    lines = run_ruby(<<~RUBY)
      require "json"
      before = Object.autoload?(:Mml)
      result = Plurimath.warm!.equal?(Plurimath)
      after = Object.autoload?(:Mml)
      converted = Plurimath::Math::WARM_SAMPLES.all? do |type, text|
        Plurimath::Math.parse(text, type).to_mathml.include?("<math")
      end
      puts JSON.generate([before, result, after, converted])
    RUBY
    expect(JSON.parse(lines.first)).to eq(["mml", true, nil, true])
  end

  it "warms only the requested notations in a cold process" do
    lines = run_ruby(<<~RUBY)
      require "json"
      Plurimath.warm!(types: %i[asciimath])
      puts JSON.generate([
        Object.const_defined?(:Amath),
        Object.const_defined?(:Latexmath),
        Object.autoload?(:Mml),
      ])
    RUBY
    expect(JSON.parse(lines.first)).to eq([true, false, "mml"])
  end

  it "skips notations already warmed on this Ractor" do
    lines = run_ruby(<<~RUBY)
      require "json"
      Plurimath.warm!(types: %i[asciimath])
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      200.times { Plurimath.warm!(types: %i[asciimath]) }
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      puts JSON.generate(elapsed < 0.5)
    RUBY
    expect(lines).to eq(["true"])
  end

  it "skips a notation whose stage gem cannot be loaded" do
    Dir.mktmpdir do |blocked|
      File.write(File.join(blocked, "umath.rb"),
                 "raise LoadError.new('cannot load such file -- umath')\n")
      lines = run_ruby(<<~RUBY, extra_paths: [blocked])
        require "json"
        result = Plurimath.warm!(types: %i[asciimath unicode]).equal?(Plurimath)
        puts JSON.generate([
          result,
          Object.const_defined?(:Umath),
          Plurimath::Math.parse("x^2", :asciimath).to_asciimath,
        ])
      RUBY
      expect(JSON.parse(lines.first)).to eq([true, false, "x^(2)"])
    end
  end
end
