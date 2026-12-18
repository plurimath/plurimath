require "spec_helper"
require "umath"

RSpec.describe Plurimath::UnicodeMath::Parse do
  it "parses through the umath gem, with no in-tree grammar or transform" do
    expect(described_class.ancestors).not_to include(Parsanol::Parser)
    expect(Plurimath::UnicodeMath.const_defined?(:Transform, false)).to be(false)
    expect(Plurimath::UnicodeMath.const_defined?(:ParsingRules, false)).to be(false)

    allow(Umath).to receive(:parse).and_call_original
    Plurimath::Math.parse("a/b", :unicode)

    expect(Umath).to have_received(:parse).once
  end

  it "needs the caller's text for the native engine" do
    text = Plurimath::UnicodeMath::Parser.new("a/b").text

    expect { described_class.new.parse(text, mode: :native) }
      .to raise_error(ArgumentError, /source/)
  end

  modes = %i[ruby native].freeze
  [
    ["0xFF", :en, "FF", 16],
    ["1.2", :en, "1.2", nil],
    ["1٫2", :ar, "1٫2", nil],
  ].each do |input, locale, value, base|
    modes.each do |mode|
      context "with the #{mode} engine for #{input}" do
        before do
          skip "Parsanol native engine is unavailable" if mode == :native && !Parsanol::Native.available?
        end

        it "preserves the Formula for #{input}" do
          Plurimath.with_configuration do |config|
            config.locale = locale
            text = Plurimath::UnicodeMath::Parser.new(input).text
            tree = described_class.new.parse(text, mode: mode, source: input)
            nodes = Plurimath::UnicodeMath::Mapper::Rules.new.apply(tree)
            formula = Plurimath::Math::Formula.new(Array(nodes))
            expected = Plurimath::Math::Number.new(value, base: base)

            expect(formula.value).to eq([expected])
          end
        end
      end
    end
  end
end
