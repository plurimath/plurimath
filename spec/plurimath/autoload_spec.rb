# frozen_string_literal: true

require "spec_helper"

# rubocop:disable-next RSpec/DescribeClass
RSpec.describe "Gem autoloads" do
  def unresolved_autoloads(*modules)
    modules.flat_map do |mod|
      mod.constants(false).filter_map do |name|
        next unless mod.autoload?(name)

        begin
          mod.const_get(name, false)
          "#{mod}::#{name} is still pending" if mod.autoload?(name)
        rescue NameError, LoadError => e
          "#{mod}::#{name} (#{e.class})"
        end
      end
    end
  end

  it "resolves every Plurimath and Plurimath::Math autoload to the constant it names" do
    expect(unresolved_autoloads(Plurimath, Plurimath::Math)).to be_empty
  end

  it "exposes the top-level error aliases" do
    expect(Plurimath::ParseError).to be(Plurimath::Math::ParseError)
    expect(Plurimath::InvalidTypeError).to be(Plurimath::Math::InvalidTypeError)
  end
end
