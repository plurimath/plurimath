# frozen_string_literal: true

require "spec_helper"
require "amath"

RSpec.describe Plurimath::Asciimath::Parser do
  describe "asciimath_engine" do
    it "runs the Ruby engine by default" do
      context = Plurimath::Context.new(Plurimath::Configuration.new)
      engine = nil
      Plurimath::Context.with(context) do
        Plurimath::Math.parse("x^2 + 1", :asciimath)
        engine = Amath.last_engine
      end

      expect(engine).to eq(:ruby)
    end

    it "runs the configured native engine for typed-model parsing" do
      skip "amath native engine is not available" unless Amath.native_available?

      context = Plurimath::Context.new(
        Plurimath::Configuration.new(asciimath_engine: :native),
      )
      formula = nil
      engine = nil
      Plurimath::Context.with(context) do
        formula = Plurimath::Math.parse("x^2 + 1", :asciimath)
        engine = Amath.last_engine
      end

      expect(engine).to eq(:native)
      expect(formula.to_asciimath).to eq("x^(2) + 1")
    end

    it "runs the configured native engine on the raw-tree path" do
      skip "amath native engine is not available" unless Amath.native_available?

      context = Plurimath::Context.new(
        Plurimath::Configuration.new(asciimath_engine: :native),
      )
      native_tree = nil
      engine = nil
      Plurimath::Context.with(context) do
        native_tree = Plurimath::Asciimath::Parse.new.parse("x^2")
        engine = Amath.last_engine
      end

      expect(engine).to eq(:native)
      expect(native_tree).to eq(Plurimath::Asciimath::Parse.new.parse("x^2"))
    end
  end
end
