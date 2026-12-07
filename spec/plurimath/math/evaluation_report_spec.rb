require "spec_helper"

RSpec.describe Plurimath::Math::Evaluation::Report do
  let(:gum) { Plurimath::Math::Evaluation::Gum }

  def report(estimate, uncertainty, **options)
    gum.report(estimate: estimate, uncertainty: uncertainty, **options)
  end

  it "rounds the uncertainty to two significant digits and aligns the estimate (7.2.2)" do
    result = report("100.02147", "0.00035")

    expect(result.estimate).to eq(Rational(10002147, 100000))
    expect(result.uncertainty).to eq(Rational(35, 100000))
    expect(result.decimal_exponent).to eq(-5)
    expect(result.estimate_text).to eq("100.02147")
    expect(result.uncertainty_text).to eq("0.00035")
    expect(result.concise_digits).to eq("35")
  end

  it "states the three 7.2.2 forms" do
    result = report("100.02147", "0.00035")

    expect(result.statements(unit: "g")).to eq(["100.02147 g", "u = 0.00035 g"])
    expect(result.statements(notation: :concise, unit: "g")).to eq(["100.02147(35) g"])
    expect(result.statements(notation: :absolute, unit: "g")).to eq(["100.02147(0.00035) g"])
  end

  it "rounds half-up in exact arithmetic and keeps the estimate's place" do
    result = report("1.234567", "0.00456")

    expect(result.uncertainty_text).to eq("0.0046")
    expect(result.estimate_text).to eq("1.2346")
    expect(result.statements(notation: :concise)).to eq(["1.2346(46)"])
    # Half-up at the retained place, away from zero for a negative estimate.
    expect(report("-2.345555", "0.0001").estimate_text).to eq("-2.34556")
    expect(report("1.2345", "0.01").estimate_text).to eq("1.235")
  end

  it "moves the retained place up when rounding carries" do
    # 0.099 9 to two significant digits is 0.10: the carry moves the last
    # kept digit to the hundredths, and the estimate follows.
    result = report("0.345", "0.0999")

    expect(result.uncertainty_text).to eq("0.10")
    expect(result.estimate_text).to eq("0.35")
    expect(result.decimal_exponent).to eq(-2)
  end

  it "pads an uncertainty stated with fewer digits to the requested precision" do
    # Two significant digits are shown, as in the JCGM 101 numerical
    # tolerance: 0.02 is reported 0.020, and the estimate follows.
    result = report("-2.3456", "0.02")

    expect(result.uncertainty_text).to eq("0.020")
    expect(result.estimate_text).to eq("-2.346")
  end

  it "reports magnitudes at and above the units place" do
    result = report("1234567", "234567")

    expect(result.uncertainty_text).to eq("230000")
    expect(result.estimate_text).to eq("1230000")
    expect(result.decimal_exponent).to eq(4)
  end

  it "takes exact rationals as inputs" do
    result = report(Rational(10, 3), Rational(1, 3))

    expect(result.uncertainty_text).to eq("0.33")
    expect(result.estimate_text).to eq("3.33")
  end

  it "honours the requested number of significant digits" do
    expect(report("1.234567", "0.00456", significant_digits: 1).statements)
      .to eq(["1.235", "u = 0.005"])
    expect(report("1.234567", "0.00456", significant_digits: 3).statements)
      .to eq(["1.23457", "u = 0.00456"])
  end

  it "keeps an estimate whose uncertainty is zero as given" do
    result = report(Rational(5, 2), 0)

    expect(result.decimal_exponent).to be_nil
    expect(result.estimate_text).to eq("2.5")
    expect(result.uncertainty_text).to eq("0")
    expect(report(Rational(101, 100), 0).estimate_text).to eq("1.01")
    expect(report(Rational(1, 3), 0).estimate_text).to eq("1/3")
  end

  it "builds the display node from the reported numbers" do
    node = report("100.02147", "0.00035").to_uncertainty

    expect(node).to be_a(Plurimath::Math::Function::Uncertainty)
    expect(node.category).to eq(:standard)
    expect(node.notation).to eq(:concise)
    expect(node.value.value).to eq("100.02147")
    expect(node.magnitude.value).to eq("0.00035")
    expect(Plurimath::Math::Formula.new([node]).to_asciimath).to eq('"ustd(100.02147(35))"')
    expect(node.to_latex(options: {})).to eq("100.02147(35)")
  end

  it "refuses inputs outside the reporting contract" do
    expect { report("1", "-0.1") }.to raise_error(gum::InvalidInput, /negative/)
    expect { report(1.5, "0.1") }.to raise_error(gum::InvalidInput)
    expect { report("1", "0.1", significant_digits: 0) }.to raise_error(gum::InvalidInput, /1\.\.12/)
    expect { report("1", "0.1").statements(notation: :fancy) }.to raise_error(gum::InvalidInput, /notation/)
  end

  it "agrees with the Monte Carlo tolerance's retained exponent" do
    # numerical_tolerance is ½·10^ℓ with the ℓ this report keeps.
    ["0.0999", "0.00035", "2", "234567"].each do |uncertainty|
      result = report("1", uncertainty)
      tolerance = Plurimath::Math::Evaluation::MonteCarlo.numerical_tolerance(uncertainty, 2)
      expect(tolerance).to eq(BigDecimal("0.5") * (BigDecimal("10")**result.decimal_exponent))
    end
  end
end
