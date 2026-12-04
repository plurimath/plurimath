# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Formatter::Standard do
  describe "DEFAULT_OPTIONS" do
    it "states the grouping options every engine mirrors, with the profile's defaults" do
      expect(described_class::DEFAULT_OPTIONS).to include(
        hanging: :isolate, secondary_group_digits: 0, minimum_grouping_digits: 1,
      )
    end

    it "reaches the profile's defaults layer, with nothing stated by the caller" do
      formatter = described_class.new
      expect(formatter.defaults).to include(
        hanging: :isolate, secondary_group_digits: 0, minimum_grouping_digits: 1,
        group: ",", fraction_group: "'", times: "x"
      )
      expect(formatter.symbols).to eq({})
    end
  end

  describe "authority" do
    it "typesets under the authority as NumberFormatter does with the same one" do
      options = { authority: "itu" }
      expect(described_class.new(options: options).localized_number("1234567.891"))
        .to eq(Plurimath::NumberFormatter.new(:en, **options).localized_number("1234567.891"))
    end

    it "lets the profile's defaults yield to the authority" do
      expect(described_class.new(options: { authority: "iso-80000-1" }).localized_number("12345.6789"))
        .to eq("12 345,678 9")
      expect(described_class.new(options: { authority: "si-brochure" }).localized_number("1234"))
        .to eq("1234")
    end

    it "keeps the caller's stated symbols above the authority" do
      expect(described_class.new(options: { authority: "iso-80000-1", group: "_" }).localized_number("1234567.891"))
        .to eq("1_234_567,891")
    end

    it "leaves the output unchanged without an authority" do
      expect(described_class.new.localized_number("1234567.891")).to eq("1,234,567.891")
      expect(described_class.new(locale: :de).localized_number("1234567.891")).to eq("1,234,567.891")
    end

    it "does not leak the reserved keys into the symbols" do
      formatter = described_class.new(options: { authority: "itu", group_digits: 2 })
      expect(formatter.symbols).to eq(group_digits: 2)
      expect(formatter.defaults).to include(hanging: :isolate, group: ",")
      expect(formatter.defaults).not_to include(:authority, :format, :precision)
    end
  end

  describe "named format" do
    it "resolves the authority's named format under the inline options" do
      formatter = described_class.new(options: { authority: "iso-2533", format: "iso-5" })
      expect(formatter.localized_number("12345.6789")).to eq("1,234 6 +4")
      expect(formatter.localized_number("12345.6789", format: { digit_count: 6 })).to eq("1,234 57 +4")
    end

    it "renders the ISO 80000-1 English profile through the standard profile (plurimath#669)" do
      formatter = described_class.new(options: { authority: "iso-80000-1", format: "en" })
      expect(formatter.localized_number("60007.12345")).to eq("60 007.123 45")
      expect(formatter.localized_number("1234567.891")).to eq("1 234 567.891")
    end

    it "refuses a named format without an authority" do
      expect { described_class.new(options: { format: "iso-5" }) }
        .to raise_error(Plurimath::ConfigurationError, /with authority: set/)
    end

    it "refuses a format the authority does not declare" do
      formatter = described_class.new(options: { authority: "itu", format: "iso-5" })
      expect { formatter.localized_number("1") }
        .to raise_error(Plurimath::ConfigurationError, /unknown number format "iso-5" for authority "itu"/)
    end
  end

  describe ".set_default_options" do
    it "applies the profile defaults over the caller's options without touching them" do
      caller = { group_digits: 2 }
      options = described_class.new.set_default_options(caller)
      expect(options).to include(group_digits: 2, group: ",")
      expect(caller).to eq(group_digits: 2)
    end

    it "refuses a non-Hash options value" do
      expect { described_class.new(options: :group_digits) }
        .to raise_error(Plurimath::ConfigurationError, /invalid value :group_digits for formatter option :options/)
    end
  end
end
