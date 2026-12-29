# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Math::ParseError do
  # Parses +text+ as +type+ and returns the refusal, failing the example when
  # the input is not refused.
  def refusal(text, type)
    Plurimath::Math.parse(text, type)
    raise "expected #{type} to refuse #{text.inspect}"
  rescue described_class => e
    e
  end

  describe "diagnostics from Plurimath::Math.parse" do
    it "reports the AsciiMath refusal offsets and keeps the parser error as cause" do
      error = refusal("α/", :asciimath)
      expect(error.byte_offset).to eq(2)
      expect(error.char_offset).to eq(1)
      expect(error.category).to be_nil
      expect(error.cause).to be_a(Parslet::ParseFailed)
      expect(error.cause.cause).to be_a(Amath::ParseError)
    end

    it "reports the LaTeX refusal offsets in the original input and keeps the parser error as cause" do
      error = refusal(" {\\sin{d}", :latex)
      expect(error.byte_offset).to eq(9)
      expect(error.char_offset).to eq(9)
      expect(error.category).to be_nil
      expect(error.cause).to be_a(Parsanol::ParseFailed)
      expect(error.cause.cause).to be_a(Latexmath::ParseError)
    end

    it "reports the UnicodeMath refusal offsets and keeps the parser error as cause" do
      error = refusal("√", :unicode)
      expect(error.byte_offset).to eq(3)
      expect(error.char_offset).to eq(1)
      expect(error.category).to be_nil
      expect(error.cause).to be_a(Parsanol::ParseFailed)
      expect(error.cause.cause).to be_a(Umath::ParseError)
    end

    it "reports the pma refusal category" do
      error = refusal("quantity", :pma)
      expect(error.byte_offset).to eq(0)
      expect(error.char_offset).to eq(0)
      expect(error.category).to eq("reserved-word")
    end

    it "reports the failure cause position when no parser error records offsets" do
      error = refusal("", :latex)
      expect(error.byte_offset).to eq(0)
      expect(error.char_offset).to eq(0)
      expect(error.category).to be_nil
      expect(error.cause).to be_a(Parsanol::ParseFailed)
    end

    it "leaves the diagnostics nil for MathML XML refusals and keeps the XML error as cause" do
      error = refusal("<math><mi>x</math>", :mathml)
      expect(error.byte_offset).to be_nil
      expect(error.char_offset).to be_nil
      expect(error.category).to be_nil
      expect(error.cause).to be_a(Moxml::ParseError)
    end

    it "leaves the diagnostics nil for OMML XML refusals and keeps the XML error as cause" do
      error = refusal("<m:oMath>", :omml)
      expect(error.byte_offset).to be_nil
      expect(error.char_offset).to be_nil
      expect(error.category).to be_nil
      expect(error.cause).to be_a(Moxml::ParseError)
    end
  end

  describe "direct construction" do
    it "keeps the positional signature with nil diagnostics" do
      error = described_class.new("x", :asciimath)
      expect(error.byte_offset).to be_nil
      expect(error.char_offset).to be_nil
      expect(error.category).to be_nil
      expect(error.message).to include("Failed to parse the following formula")
    end

    it "accepts the diagnostics as keyword arguments" do
      error = described_class.new("x", :asciimath, byte_offset: 3,
                                                   char_offset: 2,
                                                   category: "no-production")
      expect(error.byte_offset).to eq(3)
      expect(error.char_offset).to eq(2)
      expect(error.category).to eq("no-production")
    end
  end
end
