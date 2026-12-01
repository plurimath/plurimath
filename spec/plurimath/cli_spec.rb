require "spec_helper"
require_relative "../support/shared_cli_examples"
require "plurimath/cli"
require "tmpdir"
require "digest"
require "fileutils"

RSpec.describe Plurimath::Cli do
  describe ".convert" do
    context "contains no argument" do
      let(:options) { ["convert"] }

      it "matches exit status" do
        expect do
          described_class.start(options)
        end.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
      end
    end

    it_behaves_like "shared CLI conversion", "cli-convert-1"

    it_behaves_like "shared CLI conversion", "cli-convert-2"

    it_behaves_like "shared CLI conversion", "cli-convert-3"

    context "with html output format" do
      it "emits the html rendering" do
        expect do
          described_class.start(["convert", "-i", "x^2", "-f", "asciimath", "-t", "html"])
        end.to output(/<sup>2<\/sup>/).to_stdout
      end
    end

    context "with unitsml output format" do
      it "emits mathml with embedded UnitsML markup" do
        expect do
          described_class.start(["convert", "-i", '"unitsml(m/s)"', "-f", "asciimath", "-t", "unitsml"])
        end.to output(/Dimension xmlns=/).to_stdout
      end
    end

    context "with an invalid output format" do
      it "exits with the invalid-format message" do
        expect do
          described_class.start(["convert", "-i", "x^2", "-t", "json"])
        end.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
      end
    end
  end

  describe ".render" do
    let(:out_path) do
      File.join(Dir.tmpdir, "plurimath_render_#{Process.pid}.svg")
    end

    after { FileUtils.rm_f(out_path) }

    context "with no input" do
      it "warns and exits non-zero" do
        expect do
          described_class.start(["render", "-o", out_path])
        end.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
      end
    end

    context "with an unsupported output extension" do
      it "exits with the unsupported-format message" do
        gif_path = File.join(Dir.tmpdir, "plurimath_render_#{Process.pid}.gif")
        expect do
          described_class.start(["render", "-i", "sum", "-o", gif_path])
        end.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
      end
    end

    context "when the logifos inputs are absent" do
      around do |example|
        saved_library = ENV.delete("LOGIFOS_LIBRARY_PATH")
        saved_font = ENV.delete("LOGIFOS_FONT")
        example.run
      ensure
        ENV["LOGIFOS_LIBRARY_PATH"] = saved_library if saved_library
        ENV["LOGIFOS_FONT"] = saved_font if saved_font
      end

      it "exits non-zero with the logifos-input guidance on stderr" do
        expect do
          described_class.start(["render", "-i", "sum", "-o", out_path])
        end.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
          .and output(/native library and a math font/).to_stderr
      end
    end

    context "when logifos is unavailable with inputs supplied" do
      let(:font_path) { File.join(Dir.tmpdir, "plurimath_render_font_#{Process.pid}.ttf") }

      before do
        File.binwrite(font_path, "FONT")
        allow(Plurimath::Math::Renderer).to receive(:available?).and_return(false)
      end

      after { FileUtils.rm_f(font_path) }

      it "exits with the logifos guidance" do
        expect do
          described_class.start(["render", "-i", "sum", "-o", out_path,
                                 "--library-path", "lib", "--font", font_path])
        end.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
      end
    end

    context "with the render boundary stubbed to succeed" do
      let(:font_path) { File.join(Dir.tmpdir, "plurimath_render_font_#{Process.pid}.ttf") }

      before do
        File.binwrite(font_path, "FONT")
        allow(Plurimath::Math::Renderer).to receive(:render).and_return("<svg/>")
      end

      after { FileUtils.rm_f(font_path) }

      it "writes the rendered bytes to the --output path" do
        described_class.start(["render", "-i", "sum", "-o", out_path,
                               "--library-path", "lib", "--font", font_path])
        expect(File.binread(out_path)).to eq("<svg/>")
      end

      it "writes bytes to stdout when --output is omitted" do
        expect do
          described_class.start(["render", "-i", "sum", "--format", "svg",
                                 "--library-path", "lib", "--font", font_path])
        end.to output("<svg/>").to_stdout
      end

      it "forwards the logifos inputs to the renderer" do
        described_class.start(["render", "-i", "sum", "-o", out_path,
                               "--library-path", "lib", "--font", font_path])
        expect(Plurimath::Math::Renderer).to have_received(:render)
          .with(a_string_matching(/<math/),
                format: :svg, library_path: "lib",
                fonts: [hash_including(
                  id: "logifos", sha256: Digest::SHA256.hexdigest("FONT"),
                )])
      end
    end

    context "with an unparseable formula" do
      it "warns and exits non-zero (ParseError is caught as Plurimath::Error)" do
        expect do
          described_class.start(["render", "-i", "{\\sin{d}", "-f", "latex", "-o", out_path])
        end.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
      end
    end

    context "used as a standalone command object" do
      it "forwards the logifos inputs into render_options" do
        font_path = File.join(Dir.tmpdir, "plurimath_render_font_#{Process.pid}.ttf")
        File.binwrite(font_path, "FONT")
        cmd = Plurimath::Cli::Render.new(
          { input: "sum", input_format: "asciimath",
            library_path: "lib", font: font_path },
        )
        opts = cmd.send(:render_options)
        expect(opts[:library_path]).to eq("lib")
        expect(opts[:fonts].first).to include(
          id: "logifos", bytes_base64: ["FONT"].pack("m0"),
        )
      end
    end

    describe "format resolution" do
      def resolved_format(opts)
        Plurimath::Cli::Render.new(opts).send(:render_format, opts[:output])
      end

      it "lets a supported --output extension win over --format" do
        expect(resolved_format(output: "x.png", format: "svg")).to eq(:png)
      end

      it "uses --format when --output has no extension" do
        expect(resolved_format(output: "x", format: "pdf")).to eq(:pdf)
      end

      it "uses --format for stdout (no --output)" do
        expect(resolved_format(format: "ps")).to eq(:ps)
      end

      it "defaults to :svg for stdout with no --format" do
        expect(resolved_format({})).to eq(:svg)
      end

      it "surfaces an unsupported extension verbatim (so the renderer errors)" do
        expect(resolved_format(output: "x.gif")).to eq(:gif)
      end
    end
  end

  describe ".convert --openmath-version" do
    def run_convert(*args)
      described_class.start(["convert", *args])
    end

    it "writes OpenMath 3 when asked" do
      expect { run_convert("-i", "x+1", "-f", "asciimath", "-t", "openmath", "--openmath-version", "3") }
        .to output(/version="3\.0"/).to_stdout
    end

    it "defaults to OpenMath 2" do
      expect { run_convert("-i", "x+1", "-f", "asciimath", "-t", "openmath") }
        .to output(/version="2\.0"/).to_stdout
    end

    it "reads OpenMath 3 input with the version option" do
      om3 = '<OMOBJ xmlns="http://www.openmath.org/OpenMath" version="3.0"><OMA><OMS cd="arith1" name="plus"/>' \
            '<OMV name="x"/><OMI>1</OMI></OMA></OMOBJ>'
      expect { run_convert("-i", om3, "-f", "openmath", "-t", "asciimath", "--openmath-version", "3") }
        .to output(/x \+ 1/).to_stdout
    end

    it "writes content MathML with the version option" do
      expect { run_convert("-i", "x+1", "-f", "asciimath", "-t", "content_mathml", "--openmath-version", "3") }
        .to output(/<apply>/).to_stdout
    end

    it "ignores the option for formats that are not versioned" do
      expect { run_convert("-i", "x+1", "-f", "asciimath", "-t", "latex", "--openmath-version", "3") }
        .to output(/x \+ 1/).to_stdout
    end

    it "rejects an unsupported version" do
      expect do
        run_convert("-i", "x+1", "-f", "asciimath", "-t", "openmath", "--openmath-version", "4")
      end.to raise_error(SystemExit) { |e| expect(e.status).to eq(1) }
        .and output(/Invalid OpenMath version: 4/).to_stderr
    end
  end
end
