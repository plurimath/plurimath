require "open3"
require "rbconfig"

# Load state is process-global, so each example runs a fresh Ruby process.
RSpec.describe Plurimath, ".load_mml" do
  lib = File.expand_path("../../lib", __dir__)

  define_method(:run_ruby) do |code|
    out, err, status = Open3.capture3(
      RbConfig.ruby, "-I#{lib}", "-e", "require 'plurimath'\n#{code}"
    )
    expect(status).to be_success, err
    out.lines.map(&:chomp)
  end

  let(:mml_loaded) { '$LOADED_FEATURES.any? { |f| f.end_with?("/mml.rb") }' }
  let(:parse) { 'Plurimath::Math.parse("<math><mi>x</mi></math>", :mathml)' }

  it "does not load mml on require" do
    expect(run_ruby("p autoload?(:Mml); p #{mml_loaded}"))
      .to eq(['"mml"', "false"])
  end

  it "loads mml on the first MathML parse with unchanged output" do
    expected = <<~MATHML.inspect
      <math xmlns="http://www.w3.org/1998/Math/MathML" display="block" displaystyle="true">
        <mi>x</mi>
      </math>
    MATHML
    lines = run_ruby("f = #{parse}; p #{mml_loaded}; p f.to_asciimath; " \
                     "p f.to_mathml")
    expect(lines).to eq(["true", '"x"', expected])
  end

  it "leaves the mml XML adapter unset, and honors an explicit mml_adapter" do
    expect(run_ruby("#{parse}; p Mml::V4::Configuration.adapter").last)
      .to eq("nil")
    lines = run_ruby("Plurimath.mml_adapter(:moxml); p #{mml_loaded}; " \
                     "#{parse}; p Mml::V4::Configuration.adapter")
    expect(lines).to eq(["true", ":moxml"])
  end

  it "leaves the process-wide lutaml XML adapter to the host" do
    lines = run_ruby("Plurimath.mml_adapter(:moxml); #{parse}; " \
                     "p Mml::V4::Configuration.adapter; " \
                     "p Lutaml::Model::Config.xml_adapter_type")
    expect(lines).to eq([":moxml", "nil"])
  end

  it "does not load mml on a non-MathML parse" do
    lines = run_ruby('f = Plurimath::Math.parse("x", :asciimath); ' \
                     "p #{mml_loaded}; p f.to_asciimath")
    expect(lines).to eq(["false", '"x"'])
  end

  it "loads mml when an AsciiMath unit is parsed" do
    lines = run_ruby('Plurimath::Math.parse(\'"unitsml(m)"\', :asciimath); ' \
                     "p #{mml_loaded}")
    expect(lines).to eq(["true"])
  end

  it "resolves Mml through the autoload" do
    expect(run_ruby("p Mml.is_a?(Module); p #{mml_loaded}"))
      .to eq(%w[true true])
  end
end
