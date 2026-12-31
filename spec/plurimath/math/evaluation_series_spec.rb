# frozen_string_literal: true

require "spec_helper"
require "unitsml"

RSpec.describe Plurimath::Math::Evaluation::Series do
  let(:series) do
    described_class.from_magnitudes(
      %w[9.8 10.0 10.2], unit: "V", axis: %w[t0 t1 t2]
    )
  end
  let(:voltage) { described_class.from_magnitudes(%w[1 2 4], unit: "V") }

  def quantity(value, unit)
    Unitsml::Quantity.new(value: value, unit: unit)
  end

  def text(value)
    described_class.decimal_text(value)
  end

  describe "construction" do
    it "carries one unit and an optional index axis" do
      expect(series.count).to eq(3)
      expect(series.unit).to eq("V")
      expect(series.axis).to eq(%w[t0 t1 t2])
      expect(series.magnitudes).to eq([49r / 5, 10r, 51r / 5])
    end

    it "refuses an empty series or a mismatched axis" do
      expect { described_class.new([]) }.to raise_error(described_class::InvalidSeries)
      expect do
        described_class.new([quantity(1, "V")], axis: %w[a b])
      end.to raise_error(described_class::InvalidSeries)
    end

    it "refuses a mixed-dimension series with DimensionMismatch" do
      expect do
        described_class.new([quantity(1, "m"), quantity(1, "s")])
      end.to raise_error(Plurimath::Errors::Evaluation::DimensionMismatch) do |error|
        expect(error.expected).to eq(quantity(1, "m").dimension_vector)
        expect(error.got).to eq(quantity(1, "s").dimension_vector)
      end
    end

    it "refuses a mixed-unit series of one dimension" do
      expect do
        described_class.new([quantity(1, "m"), quantity(100, "cm")])
      end.to raise_error(described_class::InvalidSeries, /mixed-unit/)
    end

    it "refuses binary floats as magnitudes" do
      expect do
        described_class.from_magnitudes([1.5], unit: "V")
      end.to raise_error(described_class::InvalidSeries)
    end
  end

  describe "aggregations" do
    it "counts, minimises, maximises and means in the series unit" do
      expect(described_class.count_of(voltage)).to eq(3)
      expect(text(described_class.min_of(voltage).value)).to eq("1")
      expect(text(described_class.max_of(voltage).value)).to eq("4")
      expect(text(described_class.mean_of(voltage).value)).to eq("7/3")
      expect(described_class.mean_of(voltage).norm_text).to eq("V")
      expect(text(described_class.mean_of(series).value)).to eq("10")
    end

    it "refuses a non-series operand with NotASeries carrying the operand" do
      error = begin
        described_class.max_of(42)
      rescue Plurimath::Errors::Evaluation::NotASeries => e
        e
      end
      expect(error).to be_a(Plurimath::Errors::Evaluation::NotASeries)
      expect(error.operand).to eq(42)
    end

    it "computes the JCGM 100 4.2.3 n-1 standard deviation" do
      measure = described_class.stddev_of(voltage, guard_digits: 12)
      expect(measure.variance).to eq(7r / 3)
      expect(measure.degrees_of_freedom).to eq(2)
      expect(measure.quantity.norm_text).to eq("V")
      expect(measure.exact?).to be(false)
      expect(text(measure.quantity.value)).to eq("1.52752523165")
    end

    it "reports an exact rational standard deviation without rounding" do
      values = [0, Rational(2, 3), Rational(4, 3)]
      exact = described_class.from_magnitudes(values, unit: "V")
      measure = described_class.stddev_of(exact, guard_digits: 12)
      expect(measure.variance).to eq(4r / 9)
      expect(measure.quantity.value).to eq(2r / 3)
      expect(measure.exact?).to be(true)
      expect(text(measure.quantity.value)).to eq("2/3")
    end

    it "needs at least two observations for a statistic" do
      single = described_class.from_magnitudes(%w[1], unit: "V")
      expect(text(single.mean_of.value)).to eq("1")
      expect(described_class.count_of(single)).to eq(1)
      expect do
        single.stddev_of
      end.to raise_error(Plurimath::Errors::Evaluation::UnsupportedExpressionError)
      expect do
        single.type_a
      end.to raise_error(Plurimath::Errors::Evaluation::UnsupportedExpressionError)
    end

    it "validates the guard digits" do
      expect do
        described_class.stddev_of(voltage, guard_digits: 0)
      end.to raise_error(described_class::InvalidSeries)
    end
  end

  describe "the type A standard uncertainty" do
    it "computes s/sqrt(n) at the series unit" do
      type_a = described_class.type_a(series, guard_digits: 12)
      expect(text(type_a.mean.value)).to eq("10")
      expect(type_a.sample_variance).to eq(1r / 25)
      expect(type_a.variance_of_mean).to eq(1r / 75)
      expect(type_a.degrees_of_freedom).to eq(2)
      expect(text(type_a.standard_deviation.quantity.value)).to eq("0.2")
      expect(type_a.standard_deviation.exact?).to be(true)
      expect(text(type_a.standard_uncertainty.value)).to eq("0.115470053838")
      expect(type_a.standard_uncertainty_exact?).to be(false)
      expect(type_a.exact?).to be(false)
    end

    it "keeps an exact standard uncertainty of the mean" do
      two = described_class.from_magnitudes(%w[10 12], unit: "V")
      type_a = described_class.type_a(two, guard_digits: 12)
      expect(text(type_a.mean.value)).to eq("11")
      expect(type_a.variance_of_mean).to eq(1)
      expect(type_a.standard_uncertainty.value).to eq(1)
      expect(type_a.standard_uncertainty_exact?).to be(true)
      expect(text(type_a.standard_deviation.quantity.value)).to eq("1.41421356237")
      expect(type_a.standard_deviation.exact?).to be(false)
    end

    it "builds the PM 1002 standard-category uncertainty node" do
      node = described_class.type_a(series, guard_digits: 12).uncertainty_node
      expect(node.category).to eq(:standard)
      expect(node.value.value).to eq("10")
      expect(node.magnitude.value).to eq("0.115470053838")
      expect(node.unit.text).to eq("V")
    end

    it "propagates the type A uncertainty through an expression end to end" do
      type_a = described_class.type_a(series, guard_digits: 30)
      formula = Plurimath::Math.parse("x^2", :asciimath)
      result = Plurimath::Math::Evaluation::Gum.analyze(
        formula,
        estimates: { "x" => type_a.mean.value },
        components: {
          "x" => { variance: type_a.variance_of_mean,
                   degrees_of_freedom: type_a.degrees_of_freedom },
        },
        independent: true, order: 1, guard_digits: 30
      )
      expect(result[:estimate]).to eq(100)
      expect(result[:variance]).to eq(16r / 3)
      expect(result[:effective_degrees_of_freedom]).to eq(2)
      expect(result[:degrees_of_freedom_status]).to eq(:finite)
      expect(result[:method]).to eq(:lpu)
      coverage = Plurimath::Math::Evaluation::Statistics.coverage(
        standard_uncertainty: result[:standard_uncertainty],
        probability: "0.95",
        degrees_of_freedom: result[:effective_degrees_of_freedom],
        guard_digits: 8,
      )
      expect(coverage[:coverage_factor]).to eq("4.3026527")
    end
  end

  describe "series.at(t)" do
    it "indexes by axis label when the series has an axis" do
      expect(series.position_of("t1")).to eq(1)
      expect(series.at("t1").value).to eq(10r)
      expect(series.at("t2").value).to eq(51r / 5)
    end

    it "indexes by zero-based position without an axis" do
      expect(voltage.position_of(0)).to eq(0)
      expect(voltage.at(2).value).to eq(4r)
      expect { voltage.at(3) }.to raise_error(described_class::InvalidSeries)
      expect { series.at("absent") }.to raise_error(described_class::InvalidSeries)
    end

    it "matches numeric axis labels exactly as values" do
      numeric_axis = described_class.from_magnitudes(
        %w[1 2 4], unit: "V", axis: %w[0 1 2]
      )
      expect(numeric_axis.position_of("2")).to eq(2)
      expect(numeric_axis.at("2").value).to eq(4r)
    end
  end
end
