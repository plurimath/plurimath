# frozen_string_literal: true

require "spec_helper"
require "plurimath/native"
require "plurimath/native_kernel"

RSpec.describe Plurimath::Native do
  def require_native!
    return if described_class.available?

    if ENV["PLURIMATH_REQUIRE_NATIVE"] == "1"
      raise "the Plurimath native extension is unavailable"
    end

    skip "the Plurimath native extension is unavailable on #{RUBY_PLATFORM}"
  end

  def ractor_value(ractor)
    ractor.respond_to?(:value) ? ractor.value : ractor.take
  end

  def evaluation_cases(fixture)
    path = File.expand_path("../fixtures/evaluation/#{fixture}", __dir__)
    JSON.parse(File.read(path)).fetch("cases")
  end

  def request_json_for(row)
    row.fetch("request_json") { JSON.generate(row.fetch("request")) }
  end

  # The magnus extension is a plurimath-rs cdylib, so it exports the
  # canonical C ABI the explicit-path NativeKernel loads: the parity specs
  # hand NativeKernel the very library the extension was built from.
  def native_extension_path
    path = $LOADED_FEATURES.find do |feature|
      feature.end_with?("/plurimath_native.#{RbConfig::CONFIG['DLEXT']}")
    end
    raise "the Plurimath native extension is not loaded" unless path

    path
  end

  def kernel
    @kernel ||= Plurimath::NativeKernel.new(
      native_extension_path,
      sha256: Digest::SHA256.file(native_extension_path).hexdigest,
    )
  end

  before { require_native! }

  describe "transport queries" do
    it "exposes the ABI and engine versions on both native modules" do
      expect(described_class.abi_version).to eq(1)
      expect(Plurimath::Numeric::Native.abi_version).to eq(1)
      expect(described_class.engine_version).to match(/\A\d+\.\d+\.\d+/)
      expect(Plurimath::Numeric::Native.engine_version)
        .to eq(described_class.engine_version)
    end
  end

  describe ".request_json" do
    it "serves the format facade's JSON request" do
      reply = JSON.parse(
        described_class.request_json(
          JSON.generate(op: "parse", format: "asciimath", input: "x+y"),
        ),
      )

      expect(reply["ok"]).to be(true)
      expect(reply.dig("model", "class")).to eq("Math::Formula")
    end
  end

  describe "Plurimath::Numeric::Native.evaluate_json" do
    it "returns the NativeKernel bytes for the shared numeric vectors" do
      evaluation_cases("request-numeric-v1.json").each do |row|
        request = request_json_for(row)

        expect(Plurimath::Numeric::Native.evaluate_json(request))
          .to eq(kernel.call(request)), row.fetch("id")
      end
    end

    it "returns the NativeKernel bytes for the shared quantity vectors" do
      evaluation_cases("request-quantity-v1.json").each do |row|
        request = request_json_for(row)

        expect(Plurimath::Numeric::Native.evaluate_json(request))
          .to eq(kernel.call(request)), row.fetch("id")
      end
    end

    it "keeps the typed refusal for a refused request and keeps serving" do
      rows = evaluation_cases("request-numeric-v1.json")
      refused = rows.find { |row| row["id"] == "zero-divisor" }
      request = request_json_for(refused)
      reply = Plurimath::Numeric::Native.evaluate_json(request)

      expect(reply).to eq(kernel.call(request))
      expect(JSON.parse(reply)).to include(
        "ok" => false,
        "error" => { "code" => "DivisionByZeroError" },
      )

      following = rows.find { |row| row["id"] == "addition" }
      expect(JSON.parse(Plurimath::Numeric::Native.evaluate_json(request_json_for(following))))
        .to include("ok" => true)
    end
  end

  describe "binding errors" do
    it "raises a typed error for input that is not UTF-8" do
      expect { Plurimath::Numeric::Native.evaluate_json("\xFF".b) }
        .to raise_error(EncodingError, /utf-8/i)
      expect { described_class.request_json("\xFF".b) }
        .to raise_error(EncodingError, /utf-8/i)
    end

    it "raises a typed error for a non-string request" do
      expect { Plurimath::Numeric::Native.evaluate_json({}) }
        .to raise_error(TypeError)
      expect { described_class.request_json({}) }
        .to raise_error(TypeError)
    end
  end

  describe "Ractor" do
    it "serves both transports from a worker Ractor" do
      skip_without_ractor_workers

      request = request_json_for(evaluation_cases("request-numeric-v1.json").find { |row| row["id"] == "addition" }).freeze
      parse = JSON.generate(op: "parse", format: "asciimath", input: "x+y").freeze

      # Ractor blocks cannot close over outer locals, so the transports are
      # named by constant.
      numeric = ractor_value(Ractor.new(request) do |json|
        # rubocop:disable-next RSpec/DescribedClass
        Plurimath::Numeric::Native.evaluate_json(json)
      end)
      facade = ractor_value(Ractor.new(parse) do |json|
        # rubocop:disable-next RSpec/DescribedClass
        Plurimath::Native.request_json(json)
      end)

      expect(numeric).to eq(Plurimath::Numeric::Native.evaluate_json(request))
      expect(JSON.parse(facade)).to include("ok" => true)
    end
  end
end
