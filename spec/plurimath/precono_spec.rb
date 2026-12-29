# frozen_string_literal: true

require "spec_helper"
require "precono"

RSpec.describe "Plurimath Precono integration" do
  # A real handler recording every message handed to it (no doubles).
  let(:recorder_class) do
    Class.new do
      attr_reader :diagnostics, :events

      def initialize
        @diagnostics = []
        @events = []
      end

      def emit_diagnostic(diagnostic)
        @diagnostics << diagnostic
      end

      def emit_log_event(event)
        @events << event
      end
    end
  end

  let(:sink) { recorder_class.new }

  describe Plurimath::Diagnostics do
    it "declares a valid plurimath profile" do
      profile = Plurimath.precono_profile
      expect(Precono.validate_profile(profile)).to be_empty
      expect(profile["source"]).to eq("plurimath")
      expect(profile["channels"].map { |channel| channel["name"] })
        .to include("plurimath.parse", "plurimath.deprecation")
    end

    it "exposes a frozen, shareable profile" do
      expect(Plurimath.precono_profile).to be_frozen
      if defined?(Ractor)
        expect(Ractor.shareable?(Plurimath.precono_profile)).to be(true)
      end
    end

    it "exposes the declared channels through the provider API" do
      expect(Plurimath.precono_channels).to eq(Plurimath.precono_profile["channels"])
      expect(described_class.channels.map { |channel| channel["name"] })
        .to include("plurimath.parse")
    end

    it "builds a valid diagnostic for a declared code" do
      diagnostic = described_class.diagnostic(
        code: "PLURIMATH_SHAREABLE_METHOD_FALLBACK",
        message: "fallback",
      )
      expect(diagnostic).to be_a(Precono::Diagnostic)
      expect(diagnostic.source).to eq("plurimath")
      expect(diagnostic.severity).to eq("warning")
      expect(Precono.validate("diagnostic", diagnostic.to_h)).to be_empty
      expect(
        Precono.validate_with_registry(
          "diagnostic", diagnostic.to_h, [Plurimath.precono_profile]
        ),
      ).to be_empty
    end

    it "rejects an undeclared diagnostic code" do
      expect do
        described_class.diagnostic(code: "PLURIMATH_NOPE", message: "x")
      end.to raise_error(ArgumentError, /undeclared/)
    end

    it "delivers emitted diagnostics to the configured handler" do
      described_class.with_handler(sink) do
        returned = described_class.emit(
          code: "PLURIMATH_SHAREABLE_METHOD_FALLBACK",
          message: "fallback",
          metadata: { "plurimath.method" => "Plurimath::Math::Formula#to_mathml" },
        )
        expect(sink.diagnostics).to eq([returned])
        expect(
          Precono.validate_with_registry(
            "diagnostic", returned.to_h, [Plurimath.precono_profile]
          ),
        ).to be_empty
      end
    end

    it "keeps stderr warning output through the default handler" do
      expect do
        described_class.warn(
          code: "PLURIMATH_SHAREABLE_METHOD_FALLBACK",
          message: "keep stderr",
        )
      end.to output("keep stderr\n").to_stderr
    end
  end

  describe "Plurimath::Deprecation diagnostics" do
    around do |example|
      Plurimath::Deprecation.clear!
      example.run
    ensure
      Plurimath::Deprecation.clear!
    end

    it "records a Precono diagnostic for each collected deprecation" do
      Plurimath::Deprecation.warn(feature: "precono.spec.deprecation")
      diagnostic = Plurimath::Deprecation.diagnostics.last
      expect(diagnostic).to be_a(Precono::Diagnostic)
      expect(diagnostic.code).to eq("PLURIMATH_DEPRECATION")
      expect(diagnostic.severity).to eq("warning")
      expect(diagnostic.metadata).to eq({ "plurimath.feature" => "precono.spec.deprecation" })
      expect(
        Precono.validate_with_registry(
          "diagnostic", diagnostic.to_h, [Plurimath.precono_profile]
        ),
      ).to be_empty
    end

    it "emits a LogEvent on the declared plurimath.deprecation channel" do
      Plurimath::Diagnostics.with_channel_handler(sink) do
        Plurimath::Deprecation.warn(feature: "precono.spec.channel")
      end
      event = sink.events.last
      expect(event).to be_a(Precono::LogEvent)
      expect(event.channel).to eq("plurimath.deprecation")
      expect(event.level).to eq("warn")
      expect(Precono.validate("log_event", event.to_h)).to be_empty
    end
  end

  describe "channel logging" do
    it "discards telemetry with the default NullHandler" do
      expect(
        Plurimath::Diagnostics.log("plurimath.parse", level: "info", message: "x"),
      ).to be_nil
    end

    it "rejects undeclared channels" do
      expect do
        Plurimath::Diagnostics.log("plurimath.nope", level: "info")
      end.to raise_error(ArgumentError, /undeclared channel/)
    end

    it "filters events below the channel's declared level" do
      Plurimath::Diagnostics.with_channel_handler(sink) do
        expect(
          Plurimath::Diagnostics.log("plurimath.parse", level: "debug"),
        ).to be_nil
      end
      expect(sink.events).to be_empty
    end
  end
end
