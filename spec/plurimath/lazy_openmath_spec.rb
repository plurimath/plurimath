# frozen_string_literal: true

require "open3"
require "rbconfig"

# Load state is process-global, so each example runs a fresh Ruby process.
# The openmath gem carries a LutaML model tree per version: it loads on
# first OpenMath / Content MathML use, not on every Plurimath::Math load.
RSpec.describe Plurimath, ".lazy openmath gem" do
  lib = File.expand_path("../../lib", __dir__)

  define_method(:run_ruby) do |code|
    out, err, status = Open3.capture3(
      RbConfig.ruby, "-I#{lib}", "-e", "require 'plurimath'\n#{code}"
    )
    expect(status).to be_success, err
    out.lines.map(&:chomp)
  end

  let(:openmath_loaded) do
    '$LOADED_FEATURES.any? { |f| f.end_with?("/openmath.rb") && ' \
      '!f.end_with?("/plurimath/openmath.rb") }'
  end
  let(:namespace) { "http://www.openmath.org/OpenMath" }

  it "does not load the openmath gem on require" do
    expect(run_ruby("p autoload?(:Openmath); p #{openmath_loaded}"))
      .to eq(['"openmath"', "false"])
  end

  it "does not load the openmath gem when VALID_TYPES registers the notations" do
    expect(run_ruby("Plurimath::Math::VALID_TYPES.keys; p #{openmath_loaded}"))
      .to eq(["false"])
  end

  it "does not load the openmath gem on an AsciiMath parse and MathML conversion" do
    lines = run_ruby('f = Plurimath::Math.parse("x", :asciimath); ' \
                     "f.to_mathml(display_style: false); p #{openmath_loaded}; " \
                     "p f.to_asciimath")
    expect(lines).to eq(["false", '"x"'])
  end

  it "does not load the openmath gem on a MathML parse" do
    lines = run_ruby('f = Plurimath::Math.parse("<math><mi>x</mi></math>", :mathml); ' \
                     "p #{openmath_loaded}; p f.to_asciimath")
    expect(lines).to eq(["false", '"x"'])
  end

  it "does not load the openmath gem when a plain formula is evaluated" do
    lines = run_ruby('f = Plurimath::Math.parse("1 + 1", :asciimath); ' \
                     "p f.evaluate.value; p #{openmath_loaded}")
    expect(lines).to eq(["2", "false"])
  end

  it "loads the openmath gem on the first OpenMath parse with unchanged output" do
    lines = run_ruby(<<~RUBY)
      xml = '<OMOBJ xmlns="#{namespace}"><OMA><OMS cd="arith1" name="plus"/><OMI>1</OMI><OMI>1</OMI></OMA></OMOBJ>'
      f = Plurimath::Math.parse(xml, :openmath)
      p #{openmath_loaded}
      p f.to_asciimath
    RUBY
    expect(lines).to eq(["true", '"1 + 1"'])
  end

  it "loads the openmath gem on to_openmath and to_content_mathml" do
    lines = run_ruby('f = Plurimath::Math.parse("1 + 1", :asciimath); f.to_openmath; ' \
                     "p #{openmath_loaded}; c = f.to_content_mathml; " \
                     "p c.include?('cd=\"arith1\"') && c.include?('name=\"plus\"')")
    expect(lines).to eq(["true", "true"])
  end
end
