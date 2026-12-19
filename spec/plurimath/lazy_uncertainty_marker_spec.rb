# frozen_string_literal: true

require "open3"
require "rbconfig"

# The Mathml namespace autoloads its public members (plurimath#706): a
# consumer that references the uncertainty marker predicate before any
# MathML parse has run resolves it from the namespace alone.
RSpec.describe Plurimath::Mathml, if: RUBY_ENGINE != "opal" do
  lib = File.expand_path("../../lib", __dir__)

  define_method(:run_ruby) do |code|
    out, err, status = Open3.capture3(
      RbConfig.ruby, "-I#{lib}", "-e", "require 'plurimath'\n#{code}"
    )
    expect(status).to be_success, err
    out.lines.map(&:chomp)
  end

  it "resolves UncertaintyMarker from the namespace without a parse" do
    lines = run_ruby(<<~RUBY)
      p Plurimath::Mathml.autoload?(:UncertaintyMarker)
      p Plurimath::Mathml::UncertaintyMarker.marker?("standard-uncertainty(1, 2)")
      p Plurimath::Mathml.autoload?(:UncertaintyMarker)
    RUBY
    expect(lines[0]).to include("mathml/uncertainty_marker")
    expect(lines[1]).to eq("true")
    expect(lines[2]).to eq("nil")
  end
end
