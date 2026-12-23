# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Ractor-safe nary intent names" do # rubocop:disable RSpec/DescribeClass
  before do
    skip "Ractor is required" unless defined?(Ractor) && Ractor.respond_to?(:new)
  end

  it "builds nary intent names in a worker Ractor" do
    nary = Plurimath::Math::Function::Nary
    expected = nary.intent_names
    ractor = Ractor.new { Plurimath::Math::Function::Nary.intent_names }
    actual = ractor.respond_to?(:value) ? ractor.value : ractor.take

    expect(actual).to eq(expected)
  end
end
