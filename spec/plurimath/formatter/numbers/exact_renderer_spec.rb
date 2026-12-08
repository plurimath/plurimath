# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Formatter::Numbers::ExactRenderer do
  def source(number_string)
    Plurimath::Formatter::Numbers::Source.new(number_string)
  end

  def options(symbols)
    Plurimath::Formatter::Numbers::FormatOptions.new(symbols: symbols).symbols_only
  end

  def render(number_string, symbols = {})
    described_class.new(source(number_string), options(symbols)).render
  end

  describe "#render" do
    it "renders the digits as given" do
      expect(render("1.230")).to eq("1.230")
      expect(render("007.500")).to eq("007.500")
      expect(render("0")).to eq("0")
    end

    it "groups the integer and the fraction with the configured separators" do
      expect(render("1234567.123456789",
                    group: " ", decimal: ",", fraction_group: " ", fraction_group_digits: 4))
        .to eq("1 234 567,1234 5678 9")
    end

    it "follows the hanging rule" do
      expect(render("1234", group: " ", hanging: :isolate)).to eq("1 234")
      expect(render("1234", group: " ", hanging: :fold)).to eq("1234")
    end

    it "leaves a number shorter than the minimum grouping width ungrouped" do
      expect(render("1234", group: " ", minimum_grouping_digits: 2)).to eq("1234")
      expect(render("12345", group: " ", minimum_grouping_digits: 2)).to eq("12 345")
    end

    it "renders the sign, and the positive sign when number_sign is :plus" do
      expect(render("-1.230")).to eq("-1.230")
      expect(render("-1.230", number_sign: :plus)).to eq("-1.230")
      expect(render("1.230", number_sign: :plus)).to eq("+1.230")
    end

    it "keeps the exponent text as given" do
      expect(render("1.23E-5")).to eq("1.23E-5")
      expect(render("1.23e5", decimal: ",", group: ".")).to eq("1,23e5")
    end

    it "groups an integer the source states without a fraction" do
      expect(render("1234567", group: "'")).to eq("1'234'567")
      expect(render("1.")).to eq("1")
    end

    it "refuses a nil decimal marker" do
      expect { render("1.230", decimal: nil) }.to raise_error(
        Plurimath::ConfigurationError,
        "invalid value nil for formatter option :decimal " \
        "(expected a String; without its decimal marker the number reads as another number)",
      )
    end
  end
end
