require "spec_helper"
require "open3" unless RUBY_ENGINE == "opal"

RSpec.describe Plurimath::Math::Renderer do
  describe ".normalize_format" do
    it "accepts the output format case-insensitively" do
      expect(described_class.normalize_format("SVG")).to eq(:svg)
      expect(described_class.normalize_format(:svg)).to eq(:svg)
    end

    it "raises UnsupportedRenderFormat for an unknown format" do
      expect { described_class.normalize_format(:gif) }
        .to raise_error(Plurimath::Errors::UnsupportedRenderFormat,
                        /\A\[plurimath\] Unsupported render format/)
    end

    it "accepts only svg: the raster formats retired with lasem" do
      %i[png pdf ps].each do |fmt|
        expect { described_class.normalize_format(fmt) }
          .to raise_error(Plurimath::Errors::UnsupportedRenderFormat)
      end
    end
  end

  describe ".render" do
    it "validates the format before checking availability" do
      # logifos may well be available in this environment, so an
      # availability-first implementation would raise the "unavailable" error;
      # getting the unsupported-format error proves format is checked first.
      expect { described_class.render("<math/>", format: :gif) }
        .to raise_error(Plurimath::Errors::UnsupportedRenderFormat, /Unsupported render format/)
    end

    it "raises an actionable unavailable error when logifos is absent" do
      allow(described_class::Logifos).to receive_messages(available?: false, load_error: nil)
      expect { described_class.render("<math/>", format: :svg) }
        .to raise_error(Plurimath::Errors::RenderingUnavailable, /logifos native library/)
    end

    context "with a stubbed Logifos backend" do
      let(:fake_logifos) do
        Class.new do
          class << self
            attr_reader :calls

            def render(source, **opts)
              (@calls ||= []) << [source, opts]
              "BYTES"
            end

            def available?
              true
            end

            def formats
              %i[svg]
            end

            def load_error
              nil
            end
          end
        end
      end

      before do
        stub_const("Plurimath::Math::Renderer::Logifos", fake_logifos)
      end

      it "calls the backend with the MathML and the forwarded options" do
        expect(described_class.render("<math/>", format: :svg, library_path: "lib", fonts: []))
          .to eq("BYTES")
        expect(fake_logifos.calls.last)
          .to eq(["<math/>", { format: :svg, library_path: "lib", fonts: [] }])
      end

      it "defaults to the logifos engine" do
        described_class.render("<math/>", format: :svg, library_path: "lib", fonts: [])
        expect(fake_logifos.calls).to be_one
      end
    end

    describe "engines" do
      it "raises UnsupportedRenderEngine for an unknown engine" do
        expect { described_class.render("<math/>", format: :svg, engine: :sizzle) }
          .to raise_error(Plurimath::Errors::UnsupportedRenderEngine,
                          /\A\[plurimath\] Unsupported render engine :sizzle\. Known engines are: :logifos\./)
      end

      it "accepts engine names case-insensitively" do
        expect(described_class.normalize_engine("Logifos")).to eq(:logifos)
        expect(described_class.normalize_engine(:LOGIFOS)).to eq(:logifos)
      end

      it "rejects the retired lasem engine name" do
        expect { described_class.normalize_engine(:lasem) }
          .to raise_error(Plurimath::Errors::UnsupportedRenderEngine, /:lasem/)
      end

      it "checks the selected engine's own formats" do
        expect { described_class.render("<math/>", format: :png, engine: :logifos) }
          .to raise_error(Plurimath::Errors::UnsupportedRenderFormat,
                          /Supported formats are: :svg\./)
      end

      it "raises the engine-aware unavailable error for logifos" do
        allow(described_class::Logifos).to receive_messages(available?: false, load_error: nil)
        expect { described_class.render("<math/>", format: :svg, engine: :logifos) }
          .to raise_error(Plurimath::Errors::RenderingUnavailable, /logifos native library/)
      end
    end
  end

  describe ".available_engines" do
    it "lists every engine whose backend reports availability" do
      allow(described_class::Logifos).to receive(:available?).and_return(true)
      expect(described_class.available_engines).to eq(%i[logifos])
    end

    it "is empty under Opal regardless of backends" do
      stub_const("RUBY_ENGINE", "opal")
      expect(described_class.available_engines).to eq([])
    end
  end

  describe ".available?" do
    unless RUBY_ENGINE == "opal"
      it "compiles and runs the Opal bridge without a native backend dependency" do
        script = <<~RUBY
          module Plurimath; module Math; end; end
          require "plurimath/math/renderer"
          abort "native backend available under Opal" if Plurimath::Math::Renderer.available?
          puts "native rendering unavailable"
        RUBY
        compiled, stderr, status = Open3.capture3(RbConfig.ruby, "-S", "opal", "-Ilib", "-c", "-e", script)
        expect(status).to be_success, stderr

        output, stderr, status = Open3.capture3("node", stdin_data: compiled)
        expect(status).to be_success, stderr
        expect(output).to eq("native rendering unavailable\n")
      end

    end

    it "is false under Opal regardless of the backend" do
      stub_const("RUBY_ENGINE", "opal")
      expect(described_class.available?).to be(false)
    end
  end
end
