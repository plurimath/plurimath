# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Formatter::SupportedLocales do
  describe ".key_for" do
    it "returns a supported symbol locale key" do
      expect(described_class.key_for(:fr)).to be(:fr)
    end

    it "returns a supported string locale key" do
      expect(described_class.key_for("fr-CA")).to eq(:"fr-CA")
    end

    it "returns nil for an unsupported locale" do
      expect(described_class.key_for(:unknown)).to be_nil
    end
  end

  describe ".key_for!" do
    it "returns a supported locale key" do
      expect(described_class.key_for!(:fr)).to be(:fr)
    end

    it "returns nil for a nil locale" do
      expect(described_class.key_for!(nil)).to be_nil
    end

    it "raises for an unsupported locale" do
      expect do
        described_class.key_for!(:unknown)
      end.to raise_error(
        Plurimath::Errors::UnsupportedLocale,
        /\[plurimath\] Unsupported locale :unknown\./,
      )
    end
  end

  describe ".decimal_for" do
    it "uses a supported symbol locale decimal separator" do
      expect(described_class.decimal_for(:fr, default: ".")).to eq(",")
    end

    it "uses a supported string locale decimal separator" do
      expect(described_class.decimal_for("fr-CA", default: ".")).to eq(",")
    end

    it "uses the default for an unsupported locale" do
      expect(described_class.decimal_for(:unknown, default: ".")).to eq(".")
    end
  end

  describe ".parsing_decimal_for" do
    it "keeps the Arabic decimal separator for parsing" do
      expect(described_class.parsing_decimal_for(:ar, default: ".")).to eq("٫")
    end

    it "falls back to the formatting decimal" do
      expect(described_class.parsing_decimal_for(:fr, default: ".")).to eq(",")
      expect(described_class.parsing_decimal_for(:unknown, default: ".")).to eq(".")
    end
  end
end
