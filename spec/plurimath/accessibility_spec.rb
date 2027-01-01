# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Accessibility do
  let(:mathml_namespace) { "http://www.w3.org/1998/Math/MathML" }
  let(:missing_command) do
    File.join(Dir.tmpdir, "plurimath-no-such-mathcat-command")
  end

  def parse(text, type = :asciimath)
    Plurimath::Math.parse(text, type)
  end

  def parse_xml(mathml)
    Moxml.new.parse(mathml)
  end

  describe ".mathml" do
    it "returns well-formed Presentation MathML in the MathML namespace" do
      mathml = described_class.mathml("x^2 + 1/2", :asciimath)
      root = parse_xml(mathml).root
      expect(root.name).to eq("math")
      expect(mathml).to include(%(xmlns="#{mathml_namespace}"))
      expect(root["display"]).to eq("block")
      expect(root["displaystyle"]).to eq("true")
      expect(root.element_children.map(&:name)).to eq(%w[msup mo mfrac])
    end

    it "annotates derivable constructs with MathML 4 intent by default" do
      mathml = described_class.mathml("sum_(i=1)^n i", :asciimath)
      root = parse_xml(mathml).root
      row = root.element_children.first
      expect(row.name).to eq("mrow")
      expect(row["intent"]).to eq(":sum($l,n,$naryand)")
      expect(root.xpath("//*[@arg]").map { |node| node["arg"] })
        .to eq(%w[l naryand])
    end

    it "annotates functions and matrices with intent" do
      function_doc = parse_xml(described_class.mathml("sin(x)", :asciimath))
      expect(function_doc.xpath("//*[@intent=':function']")).not_to be_empty

      matrix_doc = parse_xml(described_class.mathml("[[1,2],[3,4]]", :asciimath))
      expect(matrix_doc.xpath("//*[@intent=':matrix(2,2)']")).not_to be_empty
    end

    it "omits intent annotations when intent: false" do
      mathml = described_class.mathml("sin(x)", :asciimath, intent: false)
      expect(mathml).not_to include("intent=")
      expect(parse_xml(mathml).xpath("//*[@intent]")).to be_empty
    end

    it "accepts a Formula, a Math node, and text in several notations" do
      formula = parse("x^2 + 1")
      expect(described_class.mathml(formula))
        .to eq(described_class.mathml("x^2 + 1", :asciimath))
      expect(described_class.mathml(formula.value.first)).to include("<msup>")

      latex = described_class.mathml('\\frac{a}{b}', :latex)
      expect(parse_xml(latex).xpath("//*[local-name()='mfrac']")).not_to be_empty

      mathml_input = '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
                     "<mfrac><mi>a</mi><mi>b</mi></mfrac></math>"
      expect(parse_xml(described_class.mathml(mathml_input, :mathml)).root.name)
        .to eq("math")
    end

    it "forwards MathML writer options" do
      mathml = described_class.mathml("x^2", :asciimath, display_style: false)
      expect(parse_xml(mathml).root["displaystyle"]).to eq("false")
    end

    it "raises InvalidTypeError for an unknown notation" do
      expect { described_class.mathml("x", :bogus) }
        .to raise_error(Plurimath::Math::InvalidTypeError)
    end
  end

  describe "Plurimath module and Formula entry points" do
    it "delegates the module-level API to Accessibility" do
      expect(Plurimath.to_accessible_mathml("x+1", :asciimath))
        .to eq(described_class.mathml("x+1", :asciimath))
      expect(Plurimath.to_speech("x+1", :asciimath)).to eq("x plus 1")
      expect(Plurimath.to_braille("x+1", :asciimath)).to eq("⠭ ⠐⠖ ⠼⠁")
    end

    it "exposes the same protocol on Formula" do
      formula = parse("x+1")
      expect(formula.to_accessible_mathml)
        .to eq(described_class.mathml(formula))
      expect(formula.to_speech).to eq("x plus 1")
      expect(formula.to_braille).to eq("⠭ ⠐⠖ ⠼⠁")
    end
  end

  describe ".speech" do
    let(:vectors) do
      [
        ["x+1", :asciimath, "x plus 1"],
        ["x^2", :asciimath, "x Superscript 2"],
        ["x_1", :asciimath, "x Subscript 1"],
        ["x_1^2", :asciimath, "x Subscript 1 Superscript 2"],
        ["a/b", :asciimath, "StartFraction a Over b EndFraction"],
        ["sqrt(x)", :asciimath, "StartRoot x EndRoot"],
        ["root(3)(x)", :asciimath, "RootIndex 3 StartRoot x EndRoot"],
        ["(a+b)", :asciimath,
         "left parenthesis a plus b right parenthesis"],
        ["sin(x)", :asciimath, "sine of x"],
        ["abs(x)", :asciimath, "absolute value of x"],
        ["sum_(i=1)^n i", :asciimath, "sum from i equals 1 to n of i"],
        ["int_0^1 x dx", :asciimath, "integral from 0 to 1 of x d x"],
        ["prod_(i=1)^n i", :asciimath,
         "product from i equals 1 to n of i"],
        ["lim_(x->0) f(x)", :asciimath,
         "limit as x approaches 0 f left parenthesis x right parenthesis"],
        ["[[1,2],[3,4]]", :asciimath,
         "left square bracket StartMatrix 2 by 2 Row 1: 1, 2 " \
         "Row 2: 3, 4 EndMatrix right square bracket"],
        ["2.5", :asciimath, "2 point 5"],
        ["x <= 5 != y", :asciimath,
         "x less than or equal to 5 not equal to y"],
        ["alpha + beta", :asciimath, "alpha plus beta"],
        ['"hello world"', :asciimath, "hello world"],
        ['\\frac{a+b}{c}', :latex,
         "StartFraction a plus b Over c EndFraction"],
        ['\\sqrt[3]{x}', :latex, "RootIndex 3 StartRoot x EndRoot"],
        ['\\left( x \\right)', :latex,
         "left parenthesis x right parenthesis"],
      ]
    end

    it "renders the core construction vectors" do
      vectors.each do |text, type, expected|
        expect(described_class.speech(text, type)).to eq(expected), text
      end
    end

    it "is deterministic and non-empty" do
      vectors.each do |text, type, _expected|
        first = described_class.speech(text, type)
        second = described_class.speech(parse(text, type))
        expect(first).to eq(second)
        expect(first).not_to be_empty
      end
    end

    it "produces the same speech for the same expression in different notations" do
      expect(described_class.speech("a/b", :asciimath))
        .to eq(described_class.speech('\\frac{a}{b}', :latex))
      expect(described_class.speech("x^2", :asciimath))
        .to eq(described_class.speech("x^2", :unicode))
    end

    it "renders a fraction in every supported notation" do
      expect(described_class.speech("\\frac{a}{b}", :latex))
        .to eq("StartFraction a Over b EndFraction")
      expect(described_class.speech("a/b", :asciimath))
        .to eq("StartFraction a Over b EndFraction")
    end
  end

  describe ".braille" do
    let(:vectors) do
      [
        ["x+1", :asciimath, "⠭ ⠐⠖ ⠼⠁"],
        ["x^2", :asciimath, "⠭ ⠘ ⠼⠃ ⠐"],
        ["x_1^2", :asciimath, "⠭ ⠰ ⠼⠁ ⠐ ⠘ ⠼⠃ ⠐"],
        ["a/b", :asciimath, "⠁ ⠌ ⠃"],
        ["sqrt(x)", :asciimath, "⠜ ⠭ ⠻"],
        ["root(3)(x)", :asciimath, "⠼⠉ ⠜ ⠭ ⠻"],
        ["(a+b)", :asciimath, "⠷ ⠁ ⠐⠖ ⠃ ⠾"],
        ["sin(x)", :asciimath, "⠎⠊⠝⠑ ⠭"],
        ["2.5", :asciimath, "⠼⠃⠨⠑"],
        ["alpha + beta", :asciimath, "⠁⠇⠏⠓⠁ ⠐⠖ ⠃⠑⠞⠁"],
        ["[[1,2],[3,4]]", :asciimath,
         "⠪ ⠎⠞⠁⠗⠞ ⠍⠁⠞⠗⠊⠭ ⠼⠃ ⠃⠽ ⠼⠃ " \
         "⠗⠕⠺ ⠼⠁ ⠼⠁ ⠂ ⠼⠃ ⠗⠕⠺ ⠼⠃ ⠼⠉ ⠂ ⠼⠙ " \
         "⠑⠝⠙ ⠍⠁⠞⠗⠊⠭ ⠻"],
      ]
    end

    it "renders the core construction vectors" do
      vectors.each do |text, type, expected|
        expect(described_class.braille(text, type)).to eq(expected), text
      end
    end

    it "is deterministic, non-empty, and only emits braille cells and spaces" do
      vectors.each do |text, type, _expected|
        first = described_class.braille(text, type)
        second = described_class.braille(parse(text, type))
        expect(first).to eq(second)
        expect(first).to match(/\A[ \u2800-\u28FF]+\z/)
      end
    end

    it "selects the Nemeth-style or UEB-style fraction separator" do
      expect(described_class.braille("a/b", :asciimath, code: :nemeth))
        .to eq("⠁ ⠌ ⠃")
      expect(described_class.braille("a/b", :asciimath, code: :ueb))
        .to eq("⠁ ⠸⠌ ⠃")
      expect(described_class.braille("a/b", :asciimath, code: "UEB"))
        .to eq("⠁ ⠸⠌ ⠃")
    end

    it "spells unmapped symbols in Grade 1 words" do
      braille = described_class.braille("x <= 5", :asciimath)
      expect(braille).to include("⠇⠑⠎⠎ ⠞⠓⠁⠝")
      expect(braille).to match(/\A[ \u2800-\u28FF]+\z/)
    end
  end

  describe "engine selection and fallback" do
    it "raises AccessibilityEngineUnavailable when :mathcat is requested and absent" do
      expect do
        described_class.speech("x+1", :asciimath, engine: :mathcat, command: missing_command)
      end.to raise_error(Plurimath::Errors::AccessibilityEngineUnavailable) do |error|
        expect(error.engine).to eq("mathcat")
        expect(error.executable).to eq(missing_command)
        expect(error.message).to include("engine: :auto")
      end
    end

    it "falls back to the local generator with engine: :auto when MathCAT is absent" do
      local = described_class.speech("x^2", :asciimath)
      auto = described_class.speech("x^2", :asciimath, engine: :auto, command: missing_command)
      expect(auto).to eq(local)

      expect(described_class.braille("x^2", :asciimath, engine: :auto, command: missing_command))
        .to eq(described_class.braille("x^2", :asciimath))
    end

    it "reports engine availability" do
      expect(described_class.engines).to eq(%i[local mathcat auto])
      expect(described_class.engine_available?(:local)).to be(true)
      expect(described_class.engine_available?(:auto)).to be(true)
      expect(described_class.engine_available?(:mathcat,
                                               command: missing_command))
        .to be(false)
      expect(described_class.available_engines(command: missing_command))
        .to eq([:local])
    end

    it "raises UnsupportedAccessibilityEngine for an unknown engine" do
      expect { described_class.speech("x", :asciimath, engine: :bogus) }
        .to raise_error(Plurimath::Errors::UnsupportedAccessibilityEngine,
                        /:bogus/)
    end

    it "raises UnsupportedAccessibilityOption for a bad style or braille code" do
      expect { described_class.speech("x", :asciimath, style: :bogus) }
        .to raise_error(Plurimath::Errors::UnsupportedAccessibilityOption,
                        /style/) do |error|
          expect(error.option).to eq(:style)
          expect(error.supported).to eq(":clearspeak")
        end

      expect { described_class.braille("x", :asciimath, code: :bogus) }
        .to raise_error(Plurimath::Errors::UnsupportedAccessibilityOption,
                        /code/) do |error|
          expect(error.option).to eq(:code)
          expect(error.value).to eq(:bogus)
        end
    end

    it "accepts the style and code case-insensitively" do
      expect(described_class.speech("x", :asciimath, style: "ClearSpeak"))
        .to eq("x")
      expect(described_class.braille("a/b", :asciimath, code: "UEB"))
        .to eq("⠁ ⠸⠌ ⠃")
    end

    it "rejects unknown accessibility options" do
      expect { described_class.speech("x", :asciimath, bogus: true) }
        .to raise_error(ArgumentError, /unknown accessibility options/)
    end

    it "rejects unsupported sources and missing notation types" do
      expect { described_class.speech(42) }
        .to raise_error(ArgumentError, /expected a Plurimath::Math::Formula/)
      expect { described_class.speech("x") }
        .to raise_error(Plurimath::Math::InvalidTypeError)
    end
  end
end
