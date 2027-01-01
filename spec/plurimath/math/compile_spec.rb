# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Math::Compile do
  let(:samples) do
    {
      asciimath: "x^2 + sqrt(y)",
      latex: '\frac{a}{b} + \alpha',
      mathml: '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
              "<mfrac><mi>a</mi><mi>b</mi></mfrac></math>",
      omml: '<m:oMath xmlns:m="http://schemas.openxmlformats.org/' \
            'officeDocument/2006/math"><m:f><m:num><m:r><m:t>a' \
            "</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r>" \
            "</m:den></m:f></m:oMath>",
      unicode: "x^2+1",
      html: "&#x3b1;",
      unitsml: "m*s^-2",
      pma: "ustd(1.230, 0.004)",
      openmath: '<OMOBJ xmlns="http://www.openmath.org/OpenMath" ' \
                'version="2.0"><OMA><OMS cd="arith1" name="plus"/>' \
                "<OMI>1</OMI><OMI>2</OMI></OMA></OMOBJ>",
      content_mathml: '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
                      "<apply><plus/><cn>1</cn><cn>2</cn></apply></math>",
      typst: "x^2 + 1/2",
      lean: "theorem add_comm (a b : Nat) : a + b = b + a := by sorry",
      metamath: "$c wff |- $. $v ph ps $. $f wff ph $. $f wff ps $. " \
                "$a wff ( ph -> ps ) $. $p ax1 |- ( ph -> ps ) $= ? $.",
    }
  end

  def writer_output(formula, notation)
    case notation
    when :pma, :asciimath then formula.to_asciimath
    when :latex then formula.to_latex
    when :unicode then formula.to_unicodemath
    when :mathml then formula.to_mathml
    when :omml then formula.to_omml
    when :html then formula.to_html
    when :unitsml then formula.to_mathml(unitsml: { xml: true })
    when :openmath then formula.to_openmath
    when :content_mathml then formula.to_content_mathml
    when :typst then formula.to_typst
    when :lean then formula.to_lean
    when :metamath then formula.to_metamath
    end
  end

  def direct_output(text, notation)
    writer_output(Plurimath::Math.parse(text, notation), notation)
  end

  describe "validate" do
    it "accepts every input notation with the same sample set" do
      expect(samples.keys.map(&:to_s)).to match_array(described_class::INPUT_NOTATIONS)
      samples.each do |notation, text|
        result = described_class.validate(text, notation)
        expect(result).to be_ok
        expect(result.error).to be_nil
        expect(result.operation).to eq(:validate)
        expect(result.notation).to eq(notation.to_s)
        expect(result.output).to be_nil
        expect(result.stats).to include("bytes" => text.bytesize)
        expect(result.stats.fetch("nodes")).to be >= 1
        expect(result.stats.fetch("depth")).to be >= 0
      end
    end

    it "accepts a string notation name" do
      result = described_class.validate("x^2 + 1", "asciimath")
      expect(result).to be_ok
      expect(result.notation).to eq("asciimath")
    end

    it "reports AsciiMath refusals with offsets and the parser cause" do
      result = described_class.validate("α/", :asciimath)
      expect(result).to be_failure
      expect(result.notation).to eq("asciimath")
      expect(result.error.code).to eq("parse_error")
      expect(result.error.byte_offset).to eq(2)
      expect(result.error.char_offset).to eq(1)
      expect(result.error.category).to be_nil
      expect(result.error.cause).to be_a(Parslet::ParseFailed)
      expect(result.error.to_h["cause"]).to eq("Parslet::ParseFailed")
    end

    it "reports LaTeX refusals with offsets" do
      result = described_class.validate(" {\\sin{d}", :latex)
      expect(result).to be_failure
      expect(result.error.code).to eq("parse_error")
      expect(result.error.byte_offset).to eq(9)
      expect(result.error.char_offset).to eq(9)
      expect(result.error.cause).to be_a(Parsanol::ParseFailed)
    end

    it "reports UnicodeMath refusals with offsets" do
      result = described_class.validate("√", :unicode)
      expect(result).to be_failure
      expect(result.error.code).to eq("parse_error")
      expect(result.error.byte_offset).to eq(3)
      expect(result.error.char_offset).to eq(1)
    end

    it "reports the pma refusal category" do
      result = described_class.validate("quantity", :pma)
      expect(result).to be_failure
      expect(result.error.code).to eq("parse_error")
      expect(result.error.byte_offset).to eq(0)
      expect(result.error.char_offset).to eq(0)
      expect(result.error.category).to eq("reserved-word")
    end

    it "reports MathML and OMML XML refusals without offsets" do
      {
        mathml: "<math><mi>x</math>",
        omml: "<m:oMath>",
      }.each do |notation, text|
        result = described_class.validate(text, notation)
        expect(result).to be_failure
        expect(result.error.code).to eq("parse_error")
        expect(result.error.byte_offset).to be_nil
        expect(result.error.char_offset).to be_nil
        expect(result.error.category).to be_nil
        expect(result.error.message).to include("XML")
      end
    end

    it "reports a UnitsML refusal as a parse_error" do
      result = described_class.validate("m^x", :unitsml)
      expect(result).to be_failure
      expect(result.error.code).to eq("parse_error")
      expect(result.error.cause).to be_a(Plurimath::Math::ParseError)
      expect(result.error.message)
        .to include("The use of a variable as an exponent is not valid")
    end

    it "reports OpenMath refusals as parse_error" do
      result = described_class.validate("<OMOBJ/>", :openmath)
      expect(result).to be_failure
      expect(result.error.code).to eq("parse_error")
      expect(result.error.message).not_to be_empty
    end

    it "returns invalid_input for non-string, badly encoded and UTF-16 text" do
      inputs = [
        nil,
        42,
        Object.new,
        +"\xFF",
        "x".encode("UTF-16LE"),
      ]
      inputs.each do |text|
        result = described_class.validate(text, :asciimath)
        expect(result).to be_failure
        expect(result.error.code).to eq("invalid_input")
        expect(result.error.byte_offset).to be_nil
        expect(result.error.char_offset).to be_nil
        expect(result.error.cause).to be_nil
      end
    end
  end

  describe "normalize" do
    it "emits canonical bytes for every notation" do
      samples.each do |notation, text|
        result = described_class.normalize(text, notation)
        expect(result).to be_ok
        expected_notation = notation == :pma ? "asciimath" : notation.to_s
        expect(result.notation).to eq(expected_notation)
        expect(result.output).to eq(direct_output(text, notation))
        expect(result.output).not_to be_empty
        again = described_class.normalize(text, notation)
        expect(again.output).to eq(result.output)
        expect(again.to_h).to eq(result.to_h)
      end
    end

    it "canonicalizes equivalent LaTeX spellings" do
      dfrac = described_class.normalize('\dfrac{1}{2}', :latex)
      frac = described_class.normalize('\frac{1}{2}', :latex)
      expect(dfrac).to be_ok
      expect(dfrac.output).to eq("\\frac{1}{2}")
      expect(frac.output).to eq(dfrac.output)
    end

    it "normalizes pma to canonical AsciiMath and reports asciimath" do
      result = described_class.normalize("ustd(1.230, 0.004)", :pma)
      expect(result).to be_ok
      expect(result.notation).to eq("asciimath")
      expect(result.output).to eq(
        Plurimath::Math.parse("ustd(1.230, 0.004)", :pma).to_asciimath,
      )
    end

    it "fails with the same diagnostics as validate" do
      result = described_class.normalize("α/", :asciimath)
      expect(result).to be_failure
      expect(result.output).to be_nil
      expect(result.stats).to be_nil
      expect(result.error.code).to eq("parse_error")
      expect(result.error.byte_offset).to eq(2)
      expect(result.error.char_offset).to eq(1)
    end

    it "is idempotent for notations whose canonical form is valid input" do
      skipped = %i[unitsml pma]
      samples.each do |notation, text|
        next if skipped.include?(notation)

        first = described_class.normalize(text, notation)
        second = described_class.normalize(first.output, notation)
        expect(second).to be_ok, "#{notation}: #{second.error&.to_h}"
        expect(second.output).to eq(first.output)
      end
    end
  end

  describe "compile" do
    it "compiles each notation to MathML and LaTeX deterministically" do
      targets = %i[mathml latex]
      samples.each do |notation, text|
        targets.each do |target|
          result = described_class.compile(text, from: notation, to: target)
          expect(result).to be_ok
          expect(result.operation).to eq(:compile)
          expect(result.notation).to eq(target.to_s)
          expect(result.output).to eq(
            writer_output(Plurimath::Math.parse(text, notation), target),
          )
          expect(result.output).not_to be_empty
          again = described_class.compile(text, from: notation, to: target)
          expect(again.output).to eq(result.output)
          expect(again.to_h).to eq(result.to_h)
        end
      end
    end

    it "compiles from AsciiMath to every writable notation" do
      described_class::OUTPUT_NOTATIONS.each do |target|
        result = described_class.compile("x^2 + 1", from: :asciimath,
                                                    to: target)
        expect(result).to be_ok, "to #{target}: #{result.error&.to_h}"
        expect(result.notation).to eq(target)
        expect(result.output).to be_a(String)
        expect(result.output).not_to be_empty
        expect(described_class.compile("x^2 + 1", from: :asciimath, to: target).output)
          .to eq(result.output)
      end
    end

    it "produces the documented short conversions" do
      expect(described_class.compile('\dfrac{1}{2}', from: :latex, to: :asciimath).output)
        .to eq("frac(1)(2)")
      expect(described_class.compile("x^2", from: :asciimath, to: :latex).output)
        .to eq("x^{2}")
      expect(described_class.compile('\frac{a}{b}', from: :latex, to: :mathml).output)
        .to include("<math", "<mfrac>")
      expect(described_class.compile("x^2 + 1", from: :asciimath, to: :omml).output)
        .to include("<m:oMathPara", "<m:sup>")
      expect(described_class.compile("x^2 + 1", from: :asciimath, to: :openmath).output)
        .to include("<OMOBJ", 'version="2.0"')
      expect(described_class.compile("x^2 + 1", from: :asciimath, to: :content_mathml).output)
        .to include("<apply>")
      expect(described_class.compile("m", from: :unitsml, to: :unitsml).output)
        .to include("<Unit")
    end

    it "rejects pma as an output notation" do
      result = described_class.compile("x", from: :latex, to: :pma)
      expect(result).to be_failure
      expect(result.notation).to eq("pma")
      expect(result.output).to be_nil
      expect(result.error.code).to eq("unsupported_output_notation")
      expect(result.error.cause).to be_nil
    end

    it "rejects unknown notations on either side" do
      result = described_class.validate("x", :nope)
      expect(result).to be_failure
      expect(result.notation).to be_nil
      expect(result.error.code).to eq("invalid_notation")
      expect(result.error.message).to include("nope")

      result = described_class.compile("x", from: :nope, to: :mathml)
      expect(result.error.code).to eq("invalid_notation")
      expect(result.notation).to be_nil

      result = described_class.compile("x", from: :latex, to: :nope)
      expect(result.error.code).to eq("invalid_notation")
      expect(result.notation).to be_nil
    end

    it "reports unsupported output as a structured refusal" do
      result = described_class.compile(
        "\\begin{pmatrix}a & b\\\\ c & d\\end{pmatrix}",
        from: :latex, to: :openmath,
      )
      expect(result).to be_failure
      expect(result.output).to be_nil
      expect(result.error.code).to eq("unsupported_output")
      expect(result.error.cause).not_to be_nil
    end
  end

  describe "options" do
    it "accepts symbol keys, string keys and bare keywords identically" do
      base = described_class.validate("x^2 + 1", :asciimath,
                                      options: { max_bytes: 100, strict: true })
      strings = described_class.validate("x^2 + 1", :asciimath,
                                         options: { "max_bytes" => 100,
                                                    "strict" => true })
      keywords = described_class.validate("x^2 + 1", :asciimath,
                                          max_bytes: 100, strict: true)
      expect(strings.to_h).to eq(base.to_h)
      expect(keywords.to_h).to eq(base.to_h)
      expect(described_class.validate("x^2 + 1", :asciimath, options: nil).to_h)
        .to eq(described_class.validate("x^2 + 1", :asciimath).to_h)
    end

    it "lets keywords override the options hash" do
      result = described_class.validate("x^2 + 1", :asciimath,
                                        options: { max_bytes: 100 },
                                        max_bytes: 3)
      expect(result).to be_failure
      expect(result.error.code).to eq("input_too_large")
    end

    it "refuses unknown options and options unknown to validate" do
      result = described_class.validate("x", :asciimath, options: { bogus: 1 })
      expect(result).to be_failure
      expect(result.error.code).to eq("invalid_option")
      expect(result.error.message).to include("bogus")

      result = described_class.validate("x", :asciimath,
                                        options: { display_style: false })
      expect(result.error.code).to eq("invalid_option")

      result = described_class.validate("x", :asciimath, options: "bad")
      expect(result.error.code).to eq("invalid_option")
    end

    it "refuses invalid option values" do
      {
        { max_bytes: 0 } => "max_bytes must be a positive integer",
        { max_depth: -1 } => "max_depth must be a positive integer",
        { max_nodes: "10" } => "max_nodes must be a positive integer",
        { strict: "yes" } => "strict must be true or false",
        { locale: "" } => "locale must be a non-empty string or symbol",
        { version: 4 } => "version must be the integer 2 or 3",
        { version: "2" } => "version must be the integer 2 or 3",
      }.each do |options, message|
        result = described_class.validate("x", :asciimath, options: options)
        expect(result).to be_failure, "#{options.inspect} should fail"
        expect(result.error.code).to eq("invalid_option")
        expect(result.error.message).to eq(message)
      end
    end

    it "refuses options that do not apply to the notations" do
      cases = [
        [-> { described_class.compile("x", from: :mathml, to: :latex, options: { locale: "en" }) },
         "locale"],
        [-> { described_class.compile("x", from: :latex, to: :mathml, options: { version: 2 }) },
         "version"],
        [-> { described_class.compile("x", from: :asciimath, to: :latex, options: { display_style: false }) },
         "display_style"],
        [-> { described_class.compile("x", from: :asciimath, to: :omml, options: { intent: true }) },
         "intent"],
        [-> { described_class.compile("x", from: :asciimath, to: :omml, options: { legacy_mstyle: true }) },
         "legacy_mstyle"],
      ]
      cases.each do |call, option|
        result = call.call
        expect(result).to be_failure
        expect(result.error.code).to eq("unsupported_option")
        expect(result.error.message).to include(option)
      end
    end

    it "applies locale to localized input notations" do
      ok = described_class.validate("1,5", :asciimath, options: { locale: "de" })
      expect(ok).to be_ok
      bad = described_class.validate("1,5", :asciimath, options: { locale: "zz" })
      expect(bad).to be_failure
      expect(bad.error.code).to eq("invalid_option")
    end

    it "applies version to OpenMath and Content MathML" do
      result = described_class.compile("x + 1", from: :asciimath, to: :openmath,
                                                options: { version: 3 })
      expect(result).to be_ok
      expect(result.output).to include('version="3.0"')
      sample = '<OMOBJ xmlns="http://www.openmath.org/OpenMath" version="2.0">' \
               '<OMV name="x"/></OMOBJ>'
      v2 = described_class.validate(sample, :openmath, options: { version: 2 })
      expect(v2).to be_ok
    end

    it "applies MathML display style and legacy mstyle options" do
      plain = described_class.compile("x", from: :asciimath, to: :mathml)
      styled = described_class.compile("x", from: :asciimath, to: :mathml,
                                            options: { display_style: false })
      expect(styled).to be_ok
      expect(styled.output).not_to eq(plain.output)
      expect(styled.output).to include('displaystyle="false"')

      legacy = described_class.compile("x", from: :asciimath, to: :mathml,
                                            options: { legacy_mstyle: true })
      expect(legacy).to be_ok
      expect(legacy.output).to include("<mstyle")
    end

    it "applies MathML intent and unary function spacing options" do
      sum = "sum_(i=1)^n i"
      plain_sum = described_class.compile(sum, from: :asciimath, to: :mathml)
      intent = described_class.compile(sum, from: :asciimath, to: :mathml,
                                            options: { intent: true })
      expect(intent).to be_ok
      expect(intent.output).to include('intent=":sum(')
      expect(intent.output).not_to eq(plain_sum.output)

      spaced = described_class.compile("sin(x)", from: :asciimath, to: :mathml)
      tight = described_class.compile("sin(x)", from: :asciimath, to: :mathml,
                                                options: { unary_function_spacing: false })
      expect(spaced).to be_ok
      expect(tight).to be_ok
      expect(tight.output).not_to eq(spaced.output)
    end

    it "applies the OMML display style option" do
      omml = described_class.compile("x", from: :asciimath, to: :omml,
                                          options: { display_style: false })
      expect(omml).to be_ok
      expect(omml.output).to include("<m:oMathPara")
    end

    it "applies the presentation profile and context" do
      plain = described_class.compile("e + pi", from: :asciimath, to: :mathml)
      profiled = described_class.compile(
        "e + pi", from: :asciimath, to: :mathml,
                  options: { profile: "iso_80000_2", context: { "e" => "variable" } }
      )
      expect(profiled).to be_ok
      expect(profiled.output).not_to eq(plain.output)
      expect(profiled.output).to include("mathvariant")

      expected = Plurimath::Math.parse("e + pi", :asciimath).to_mathml(
        profile: :iso_80000_2, context: { e: :variable }, # rubocop:disable Naming/VariableNumber -- profile name
      )
      expect(profiled.output).to eq(expected)
    end

    it "refuses malformed profile and context options" do
      cases = [
        { context: { e: :variable } },
        { profile: "nope" },
        { profile: "iso_80000_2", context: { e: "bogus" } },
        { profile: "iso_80000_2", context: [1] },
        { profile: "iso_80000_2", context: { 1 => :variable } },
      ]
      cases.each do |options|
        result = described_class.compile("x", from: :asciimath, to: :mathml,
                                              options: options)
        expect(result).to be_failure, "#{options.inspect} should fail"
        expect(result.error.code).to eq("invalid_option")
      end
    end
  end

  describe "limits and strictness" do
    it "exposes the contract defaults" do
      expect(described_class::DEFAULT_MAX_BYTES).to eq(65_536)
      expect(described_class::DEFAULT_MAX_DEPTH).to eq(64)
      expect(described_class::DEFAULT_MAX_NODES).to eq(4096)
    end

    it "bounds the input byte length before parsing" do
      text = "x^2 + 1"
      ok = described_class.validate(text, :asciimath,
                                    options: { max_bytes: text.bytesize })
      expect(ok).to be_ok
      too_small = described_class.validate(text, :asciimath,
                                           options: { max_bytes: text.bytesize - 1 })
      expect(too_small).to be_failure
      expect(too_small.error.code).to eq("input_too_large")
      expect(too_small.error.message)
        .to include(text.bytesize.to_s, (text.bytesize - 1).to_s)
    end

    it "bounds the parsed tree depth" do
      text = "sqrt(sqrt(sqrt(x)))"
      base = described_class.validate(text, :asciimath)
      depth = base.stats.fetch("depth")
      expect(described_class.validate(text, :asciimath, options: { max_depth: depth }))
        .to be_ok
      limited = described_class.validate(text, :asciimath,
                                         options: { max_depth: depth - 1 })
      expect(limited).to be_failure
      expect(limited.error.code).to eq("depth_exceeded")
      expect(limited.error.message).to include(depth.to_s, (depth - 1).to_s)
    end

    it "bounds the parsed tree node count" do
      text = "x^2 + 1"
      base = described_class.validate(text, :asciimath)
      nodes = base.stats.fetch("nodes")
      expect(described_class.validate(text, :asciimath, options: { max_nodes: nodes }))
        .to be_ok
      limited = described_class.validate(text, :asciimath,
                                         options: { max_nodes: nodes - 1 })
      expect(limited).to be_failure
      expect(limited.error.code).to eq("node_limit_exceeded")
      expect(limited.error.message).to include(nodes.to_s, (nodes - 1).to_s)
    end

    it "refuses blank input and empty formulas in the strict profile" do
      blank = described_class.validate("", :asciimath)
      expect(blank).to be_failure
      expect(blank.error.code).to eq("empty_input")
      expect(described_class.validate("   \n", :asciimath).error.code)
        .to eq("empty_input")

      lenient = described_class.validate("", :asciimath,
                                         options: { strict: false })
      expect(lenient).to be_ok
      expect(lenient.stats).to eq("bytes" => 0, "nodes" => 1, "depth" => 0)
    end

    it "returns empty output in lenient mode for an empty formula" do
      normalize = described_class.normalize("", :asciimath,
                                            options: { strict: false })
      expect(normalize).to be_ok
      expect(normalize.output).to eq("")
      expect(normalize.stats).to eq("bytes" => 0, "nodes" => 1, "depth" => 0)

      compiled = described_class.compile("", from: :asciimath, to: :mathml,
                                             options: { strict: false })
      expect(compiled).to be_ok
      expect(compiled.output).to eq("")
    end

    it "refuses empty input in every notation without raising" do
      samples.each_key do |notation|
        result = described_class.validate("", notation)
        expect(result).to be_failure, "#{notation} accepted empty input"
        expect(result.error.code).to eq("empty_input")
      end
    end
  end

  describe "determinism" do
    it "returns identical results for repeated calls" do
      [
        -> { described_class.validate("x^2 + 1", :asciimath) },
        -> { described_class.normalize('\dfrac{1}{2}', :latex) },
        -> { described_class.compile('\frac{a}{b} + \alpha', from: :latex, to: :omml) },
        -> { described_class.validate("α/", :asciimath) },
      ].each do |call|
        first = call.call
        second = call.call
        expect(second.to_h).to eq(first.to_h)
        expect(second.output).to eq(first.output)
      end
    end

    it "ignores a host-configured locale" do
      text = "1,5"
      baseline = described_class.normalize(text, :asciimath).to_h
      begin
        Plurimath.configure { |config| config.locale = :de }
        expect(described_class.normalize(text, :asciimath).to_h).to eq(baseline)
        expect(described_class.validate(text, :latex).to_h)
          .to eq(described_class.validate("1,5", :latex).to_h)
        explicit = described_class.normalize(text, :asciimath,
                                             options: { locale: "de" })
        expect(explicit).to be_ok
      ensure
        Plurimath.configure { |config| config.locale = nil }
      end
    end
  end

  describe "result values" do
    it "returns frozen value objects with the contract response keys" do
      result = described_class.compile("x^2 + 1", from: :asciimath,
                                                  to: :mathml)
      expect(result).to be_frozen
      expect(result.to_h.keys).to eq(
        %w[schema operation ok notation output stats error],
      )
      expect(result.to_h["schema"]).to eq("plurimath.compile/1")
      expect(result.to_h["stats"].keys).to eq(%w[bytes nodes depth])
      expect(result.to_h.equal?(result.to_h)).to be(false)
    end

    it "exposes the failure fields as a Diagnostic" do
      result = described_class.validate("α/", :asciimath)
      expect(result).to be_frozen
      expect(result).to be_failure
      expect(result.error).to be_frozen
      expect(result.error.to_h.keys).to eq(
        %w[code message byte_offset char_offset category cause],
      )
      expect(result.to_h).to include(
        "schema" => "plurimath.compile/1",
        "operation" => "validate",
        "ok" => false,
        "notation" => "asciimath",
        "output" => nil,
        "stats" => nil,
      )
    end
  end
end
