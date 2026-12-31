# frozen_string_literal: true

require "spec_helper"
require "rbconfig"
require "tmpdir"

RSpec.describe Plurimath::Accessibility::MathcatEngine do
  let(:missing_command) do
    File.join(Dir.tmpdir, "plurimath-no-such-mathcat-command")
  end

  describe "#available?" do
    it "is false when the configured command does not exist" do
      engine = described_class.new(command: missing_command)
      expect(engine.available?).to be(false)
      expect(engine.executable).to be_nil
      expect(engine.name).to eq(:mathcat)
    end

    it "is true when the configured command is an executable file" do
      engine = described_class.new(command: RbConfig.ruby)
      expect(engine.available?).to be(true)
      expect(engine.executable).to eq(RbConfig.ruby)
    end

    it "reads the command from PLURIMATH_MATHCAT, with command: taking precedence" do
      previous = ENV.fetch("PLURIMATH_MATHCAT", nil)
      ENV["PLURIMATH_MATHCAT"] = missing_command
      expect(described_class.new.command).to eq(missing_command)
      expect(described_class.new.available?).to be(false)
      expect(described_class.new(command: RbConfig.ruby).command)
        .to eq(RbConfig.ruby)
      expect(described_class.new(command: RbConfig.ruby).available?).to be(true)
    ensure
      ENV["PLURIMATH_MATHCAT"] = previous
    end

    it "resolves a bare command on PATH" do
      skip "POSIX executable script" if Gem.win_platform?

      Dir.mktmpdir do |dir|
        path = File.join(dir, "mathcat")
        File.write(path, "#!/bin/sh\ncat >/dev/null\necho path-ok\n")
        File.chmod(0o755, path)
        previous = ENV.fetch("PATH", nil)
        ENV["PATH"] = [dir, previous].compact.join(File::PATH_SEPARATOR)
        engine = described_class.new(command: "mathcat")
        expect(engine.command).to eq("mathcat")
        expect(engine.executable).to eq(path)
        expect(engine.available?).to be(true)
        expect(engine.speech("<math/>")).to eq("path-ok")
      ensure
        ENV["PATH"] = previous
      end
    end
  end

  describe "the command contract" do
    it "invokes the default MathCAT-compatible argv and pipes MathML on stdin" do
      skip "POSIX executable script" if Gem.win_platform?

      Dir.mktmpdir do |dir|
        script = File.join(dir, "mathcat")
        File.write(script, "#!/bin/sh\nprintf 'arg:%s\\n' \"$@\"\ncat\n")
        File.chmod(0o755, script)
        engine = described_class.new(command: script)
        mathml = '<math intent=":function"></math>'

        speech = engine.speech(mathml)
        expect(speech.lines.map(&:strip)).to eq(
          ["arg:--speech", "arg:ClearSpeak", "arg:--mathml", "arg:-", mathml],
        )

        braille = engine.braille(mathml, code: :ueb)
        expect(braille.lines.map(&:strip)).to eq(
          ["arg:--braille", "arg:ueb", "arg:--mathml", "arg:-", mathml],
        )
      end
    end

    it "runs a speech_argv callable with the style and returns stdout" do
      speech_argv = lambda do |style|
        [RbConfig.ruby, "-e",
         "data = STDIN.read; puts 'style=' + ARGV[0] + ' intent=' + " \
         "(data[/intent=\"([^\"]+)\"/, 1] || 'none')", style]
      end
      engine = described_class.new(command: RbConfig.ruby,
                                   speech_argv: speech_argv)
      mathml = Plurimath::Accessibility.mathml("sum_(i=1)^n i", :asciimath)
      expect(engine.speech(mathml))
        .to start_with("style=ClearSpeak intent=:sum($l,n,$naryand)")
      expect(engine.speech(mathml, style: "ClearSpeak.Prefix"))
        .to start_with("style=ClearSpeak.Prefix")
    end

    it "runs a braille_argv callable with the braille code and returns stdout" do
      braille_argv = lambda do |code|
        [RbConfig.ruby, "-e",
         "data = STDIN.read; puts 'code=' + ARGV[0] + " \
         "' math=' + (data.include?('<math') ? 'yes' : 'no')", code]
      end
      engine = described_class.new(command: RbConfig.ruby,
                                   braille_argv: braille_argv)
      expect(engine.braille("<math></math>", code: :ueb))
        .to eq("code=ueb math=yes")
    end

    it "raises AccessibilityEngineFailed on a non-zero exit status" do
      engine = described_class.new(
        command: RbConfig.ruby,
        speech_argv: ->(_style) {
          [RbConfig.ruby, "-e", "warn 'boom'; exit 3"]
        },
      )
      expect { engine.speech("<math/>") }
        .to raise_error(Plurimath::Errors::AccessibilityEngineFailed) do |error|
          expect(error.engine).to eq("mathcat")
          expect(error.status).to eq(3)
          expect(error.stderr).to include("boom")
          expect(error.message).to include("exit status 3")
        end
    end

    it "raises AccessibilityEngineFailed when the command prints nothing" do
      engine = described_class.new(
        command: RbConfig.ruby,
        speech_argv: ->(_style) { [RbConfig.ruby, "-e", ""] },
      )
      expect { engine.speech("<math/>") }
        .to raise_error(Plurimath::Errors::AccessibilityEngineFailed,
                        /produced no output/)
    end

    it "raises AccessibilityEngineUnavailable when the executable disappears" do
      engine = described_class.new(
        command: missing_command,
        speech_argv: ->(_style) {
          ["#{missing_command}-argv", "-e", "puts 'x'"]
        },
      )
      expect { engine.speech("<math/>") }
        .to raise_error(Plurimath::Errors::AccessibilityEngineUnavailable) do |error|
          expect(error.executable).to eq("#{missing_command}-argv")
        end
    end
  end

  describe "Accessibility integration" do
    it "uses the external engine with intent-annotated MathML when available" do
      speech_argv = lambda do |style|
        [RbConfig.ruby, "-e",
         "data = STDIN.read; puts 'ext:' + ARGV[0] + ':' + " \
         "(data.include?('intent=') ? 'intent' : 'plain')", style]
      end
      braille_argv = lambda do |code|
        [RbConfig.ruby, "-e",
         "STDIN.read; puts 'ext-braille:' + ARGV[0]", code]
      end
      expected = "ext:ClearSpeak:intent"

      expect(Plurimath::Accessibility.speech(
               "sum_(i=1)^n i", :asciimath,
               engine: :auto, command: RbConfig.ruby,
               speech_argv: speech_argv, braille_argv: braille_argv
             )).to eq(expected)

      engine = described_class.new(command: RbConfig.ruby, speech_argv: speech_argv)
      expect(Plurimath::Accessibility.speech("sum_(i=1)^n i", :asciimath, engine: engine))
        .to eq(expected)

      braille = Plurimath::Accessibility.braille("x+1", :asciimath, engine: :mathcat, command: RbConfig.ruby, speech_argv: speech_argv, braille_argv: braille_argv)
      expect(braille).to eq("ext-braille:nemeth")
    end
  end
end
