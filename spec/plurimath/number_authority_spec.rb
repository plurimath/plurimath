# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::NumberFormatter do
  describe "number authorities (plurimath#657)" do
    it "ships the audited authorities with their sources" do
      expect(Plurimath::Formatter::Numbers::Authorities.ids)
        .to eq(%w[metanorma iso-80000-1 iso-2533 itu si-brochure plain])
      sources = Plurimath::Formatter::Numbers::Authorities.fetch("iso-80000-1").sources
      expect(sources.map { |s| s[:std] }).to include("ISO/IEC Directives Part 2", "ISO 80000-1")
    end

    it "renders the ISO 80000-1 conventions: comma decimal, threes on both sides, hanging digit isolated" do
      formatter = described_class.new(:en, authority: "iso-80000-1")
      expect(formatter.localized_number("60007.12345")).to eq("60 007,123 45")
      expect(formatter.localized_number("1234")).to eq("1 234")
      expect(formatter.localized_number("-0.234")).to eq("-0,234")
    end

    it "renders the ISO 80000-1 English profile: the point decimal, the layout unchanged (plurimath#669)" do
      formatter = described_class.new(:en, authority: "iso-80000-1", format: "en")
      expect(formatter.localized_number("60007.12345")).to eq("60 007.123 45")
      expect(formatter.localized_number("1234567.891")).to eq("1 234 567.891")
      expect(formatter.localized_number("1234")).to eq("1 234")
      # opt-in: the authority's own profile keeps the comma
      expect(described_class.new(:en, authority: "iso-80000-1").localized_number("60007.12345"))
        .to eq("60 007,123 45")
      # per call as well as per formatter
      expect(described_class.new(:en, authority: "iso-80000-1").localized_number("60007.12345", format: "en"))
        .to eq("60 007.123 45")
    end

    it "inherits ISO 2533 from ISO 80000-1 and resolves its named formats" do
      formatter = described_class.new(:en, authority: "iso-2533")
      expect(formatter.localized_number("60007.12345")).to eq("60 007,123 45")
      expect(formatter.localized_number("32232.232", format: "iso-5")).to eq("3,223 2 +4")
      expect(formatter.localized_number("32232.232", format: :iso_6)).to eq("3,223 22 +4")
      expect(formatter.localized_number("32232.232", format: "nodecimal")).to eq("32 232")
      # its tables typeset a zero exponent with its sign (plurimath#678)
      expect(formatter.localized_number("9.8198", format: "iso-5")).to eq("9,819 8 +0")
      expect(formatter.localized_number("9.8198", format: "iso-6")).to eq("9,819 80 +0")
    end

    it "selects the authority per call as well as per formatter" do
      expect(described_class.new(:en).localized_number("1234567.891", authority: "itu"))
        .to eq("1'234'567.891")
      expect(described_class.new(:en).localized_number("1234567.891")).to eq("1,234,567.891")
    end

    it "resolves the SI Brochure decimal per language and folds the hanging digit" do
      en = described_class.new(:en, authority: "si-brochure")
      fr = described_class.new(:fr, authority: "si-brochure")
      expect(fr.localized_number("1234.567")).to eq("1234,567")
      expect(fr.localized_number("12345.567")).to eq("12 345,567")
      expect(en.localized_number("12345.6789")).to eq("12 345.678 9")
    end

    it "carries the Metanorma base exponent glyph and the plain ungrouped profile" do
      expect(described_class.new(:en, authority: "metanorma").localized_number("14000", format: { notation: :e }))
        .to eq("1.4000E4")
      expect(described_class.new(:en, authority: "plain").localized_number("1234567.891")).to eq("1234567.891")
    end

    it "keeps structured results" do
      result = described_class.new(:en, authority: "iso-2533").formatted_number("32232.232", format: "iso-5")
      expect(result).to be_a(Plurimath::Formatter::Numbers::FormattedNotation)
      expect(result.to_s).to eq("3,223 2 +4")
    end

    it "layers caller options over the authority" do
      formatter = described_class.new(:en, authority: "iso-80000-1")
      expect(formatter.localized_number("60007.12345", format: { decimal: "." })).to eq("60 007.123 45")
      expect(formatter.localized_number("60007.12345", format: { precision: 0 })).to eq("60 007")
      # the template wins over the authority's separators (its fraction run
      # groups nothing: no fraction group character), precision is untouched
      expect(described_class.new(:en, authority: "iso-80000-1", localize_number: "#,##0.###")
        .localized_number("60007.12345")).to eq("60,007.12345")
    end

    it "fails loudly on unknown authorities and formats" do
      expect { described_class.new(:en, authority: "iso-9999").localized_number("1") }
        .to raise_error(Plurimath::ConfigurationError, /unknown number authority "iso-9999"/)
      expect { described_class.new(:en, authority: "itu").localized_number("1", format: "iso-5") }
        .to raise_error(Plurimath::ConfigurationError, /unknown number format "iso-5" for authority "itu"/)
    end

    it "keeps the legacy error for a String format without an authority" do
      expect { described_class.new(:en).localized_number("1", format: "decimal=,") }
        .to raise_error(Plurimath::ConfigurationError, /invalid value "decimal=," for formatter option :format/)
    end
  end

  describe "CLDR grouping config (plurimath#659)" do
    it "groups by the secondary size the Indian pattern states" do
      expect(described_class.new(:hi).localized_number("1234567.891")).to eq("12,34,567.891")
      expect(described_class.new(:"en-IN").localized_number("1234567.891")).to eq("12,34,567.891")
    end

    it "honours minimumGroupingDigits: four digits ungrouped, five grouped" do
      expect(described_class.new(:es).localized_number("1234.5")).to eq("1234,5")
      expect(described_class.new(:es).localized_number("12345.5")).to eq("12.345,5")
      expect(described_class.new(:en).localized_number("1234.5")).to eq("1,234.5")
    end

    it "lets the localize_number template and inline options win over the locale config" do
      expect(described_class.new(:hi, localize_number: "#,##0.###").localized_number("1234567.891")).to eq("1,234,567.891")
      expect(described_class.new(:hi).localized_number("1234567.891", format: { secondary_group_digits: 0 })).to eq("1,234,567.891")
      expect(described_class.new(:es).localized_number("1234.5", format: { minimum_grouping_digits: 1 })).to eq("1.234,5")
    end

    it "carries the same keys in the no-rhoella fallback table" do
      expect(Plurimath::Formatter::SupportedLocales::LOCALES[:"en-IN"][:secondary_group_digits]).to eq(2)
      expect(Plurimath::Formatter::SupportedLocales::LOCALES[:"pt-PT"][:minimum_grouping_digits]).to eq(2)
      expect(Plurimath::Formatter::SupportedLocales::LOCALES[:"it-CH"][:minimum_grouping_digits]).to eq(2)
    end
  end

  describe "hanging-digit grouping (plurimath#658)" do
    def render(digits, **format)
      described_class.new(:en).localized_number(digits, format: format)
    end

    it "isolates the hanging digit by default" do
      expect(render("1234")).to eq("1,234")
      expect(render("12345")).to eq("12,345")
      expect(render("123456")).to eq("123,456")
    end

    it "folds a lone leading digit into the next group" do
      expect(render("1234", hanging: :fold)).to eq("1234")
      expect(render("1234", hanging: "fold")).to eq("1234")
      expect(render("12345", hanging: :fold)).to eq("12,345")
      expect(render("123456", hanging: :fold)).to eq("123,456")
      expect(render("1234567", hanging: :fold)).to eq("1,234,567")
    end

    it "folds against the padded digit string, like the grouping rule" do
      expect(render("32", hanging: :fold, padding_digits: 6, group: " ")).to eq("000 032")
      expect(render("999", hanging: :fold, padding_digits: 4)).to eq("0999")
    end

    it "is a no-op for notation coefficients, whose integer part never exceeds three digits" do
      expect(described_class.new(:en).localized_number("12345", format: { notation: :engineering, hanging: :fold }))
        .to eq("12.345 × 10^3")
      expect(described_class.new(:en).localized_number("12345", format: { notation: :engineering }))
        .to eq("12.345 × 10^3")
    end

    it "rejects other values" do
      expect { render("1234", hanging: :drop) }
        .to raise_error(Plurimath::ConfigurationError, /invalid value :drop for formatter option :hanging/)
    end
  end
end
