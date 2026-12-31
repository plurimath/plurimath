require "spec_helper"
require "plurimath/pandoc_filter"
require "stringio"

RSpec.describe Plurimath::PandocFilter do
  let(:fixture_path) do
    File.expand_path("../../integrations/pandoc/fixtures/sample.json", __dir__)
  end
  let(:fixture) { JSON.parse(File.read(fixture_path)) }

  def run_filter(argv, input = "")
    output = StringIO.new
    error = StringIO.new
    status = described_class.run(argv,
                                 input: StringIO.new(input),
                                 output: output, error: error)
    { status: status, output: output.string, error: error.string }
  end

  def with_env(values)
    saved = values.keys.to_h { |key| [key, ENV.fetch(key, nil)] }
    values.each do |key, value|
      value.nil? ? ENV.delete(key) : ENV[key] = value
    end
    yield
  ensure
    saved.each do |key, value|
      value.nil? ? ENV.delete(key) : ENV[key] = value
    end
  end

  describe "default LaTeX to MathML conversion (auto emit)" do
    let(:result) { run_filter([fixture_path]) }
    let(:document) { JSON.parse(result[:output]) }

    it "exits successfully" do
      expect(result[:status]).to eq(0)
      expect(result[:error]).to be_empty
    end

    it "keeps the document envelope and non-Math nodes" do
      expect(document["pandoc-api-version"]).to eq(fixture["pandoc-api-version"])
      expect(document["meta"]).to eq(fixture["meta"])
      expect(document["blocks"][0]["c"][0]).to eq({ "t" => "Str", "c" => "The" })
      expect(document["blocks"][0]["c"][6]).to eq({ "t" => "Str", "c" => "is" })
    end

    it "emits inline math as RawInline html with display=inline" do
      node = document["blocks"][0]["c"].find do |item|
        item["t"] == "RawInline" && item["c"][1].include?("mfrac")
      end
      expect(node["c"][0]).to eq("html")
      expect(node["c"][1]).to include("<math")
      expect(node["c"][1]).to include('display="inline"')
      expect(node["c"][1]).not_to include('display="block"')
      expect(node["c"][1]).to include("<mfrac>")
    end

    it "emits display math as RawBlock html with display=block" do
      node = document["blocks"][1]["c"][0]
      expect(node["t"]).to eq("RawBlock")
      expect(node["c"][0]).to eq("html")
      expect(node["c"][1]).to include("<msup>")
      expect(node["c"][1]).to include('display="block"')
    end
  end

  describe "--emit math" do
    it "rewrites the Math node text in place" do
      document = {
        "pandoc-api-version" => [1, 23, 1],
        "meta" => {},
        "blocks" => [
          {
            "t" => "Para",
            "c" => [{ "t" => "Math",
                      "c" => [{ "t" => "InlineMath" }, "x^2 + 1"] }],
          },
        ],
      }
      result = run_filter(["--from", "asciimath", "--to", "latex", "--emit", "math"],
                          JSON.generate(document))
      node = JSON.parse(result[:output])["blocks"][0]["c"][0]
      expect(result[:status]).to eq(0)
      expect(node["t"]).to eq("Math")
      expect(node["c"][0]).to eq({ "t" => "InlineMath" })
      expect(node["c"][1]).to eq("x^{2} + 1")
    end
  end

  describe "--emit raw" do
    it "writes RawInline with the target format name" do
      document = {
        "pandoc-api-version" => [1, 23, 1],
        "meta" => {},
        "blocks" => [
          {
            "t" => "Para",
            "c" => [{ "t" => "Math",
                      "c" => [{ "t" => "InlineMath" }, "x^2 + 1"] }],
          },
        ],
      }
      result = run_filter(["--from", "asciimath", "--to", "latex", "--emit", "raw"],
                          JSON.generate(document))
      node = JSON.parse(result[:output])["blocks"][0]["c"][0]
      expect(node["t"]).to eq("RawInline")
      expect(node["c"]).to eq(["latex", "x^{2} + 1"])
    end

    it "writes OMML as raw openxml" do
      result = run_filter(["--to", "omml"], File.read(fixture_path))
      node = JSON.parse(result[:output])["blocks"][1]["c"][0]
      expect(node["t"]).to eq("RawBlock")
      expect(node["c"][0]).to eq("openxml")
      expect(node["c"][1]).to include("m:oMath")
    end
  end

  describe "environment variables" do
    it "uses PLURIMATH_FROM and PLURIMATH_TO when flags are absent" do
      document = {
        "pandoc-api-version" => [1, 23, 1],
        "meta" => {},
        "blocks" => [
          {
            "t" => "Para",
            "c" => [{ "t" => "Math",
                      "c" => [{ "t" => "InlineMath" }, "x^2 + 1"] }],
          },
        ],
      }
      result = with_env("PLURIMATH_FROM" => "asciimath",
                        "PLURIMATH_TO" => "latex",
                        "PLURIMATH_EMIT" => "math") do
        run_filter([], JSON.generate(document))
      end
      node = JSON.parse(result[:output])["blocks"][0]["c"][0]
      expect(node["c"][1]).to eq("x^{2} + 1")
    end
  end

  describe "error handling" do
    let(:bad_document) do
      {
        "pandoc-api-version" => [1, 23, 1],
        "meta" => {},
        "blocks" => [
          {
            "t" => "Para",
            "c" => [{ "t" => "Math",
                      "c" => [{ "t" => "InlineMath" }, "\\frac{a}{b"] }],
          },
        ],
      }
    end

    it "leaves an unconvertible Math node unchanged and warns" do
      result = run_filter(["--emit", "math"], JSON.generate(bad_document))
      expect(result[:status]).to eq(0)
      expect(result[:error]).to include("cannot convert Math node")
      node = JSON.parse(result[:output])["blocks"][0]["c"][0]
      expect(node).to eq(bad_document["blocks"][0]["c"][0])
    end

    it "exits 1 on the first failure under --strict" do
      result = run_filter(["--strict"], JSON.generate(bad_document))
      expect(result[:status]).to eq(1)
      expect(result[:output]).to be_empty
      expect(result[:error]).to include("cannot convert Math node")
    end

    it "rejects unknown notations" do
      result = run_filter(["--to", "json"], JSON.generate(bad_document))
      expect(result[:status]).to eq(1)
      expect(result[:error]).to include("unknown output notation")
    end

    it "rejects unknown flags" do
      result = run_filter(["--bogus"], JSON.generate(bad_document))
      expect(result[:status]).to eq(1)
      expect(result[:error]).to include("unknown option: --bogus")
    end

    it "reports malformed JSON" do
      result = run_filter([], "{not json")
      expect(result[:status]).to eq(1)
      expect(result[:error]).to include("plurimath-pandoc:")
    end
  end

  describe "--help" do
    it "prints usage and exits 0" do
      result = run_filter(["--help"])
      expect(result[:status]).to eq(0)
      expect(result[:output]).to include("Usage: plurimath-pandoc")
    end
  end
end
