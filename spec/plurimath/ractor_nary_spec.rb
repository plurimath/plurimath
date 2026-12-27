# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Ractor-safe nary intent names" do # rubocop:disable RSpec/DescribeClass
  before do
    skip_without_ractor_workers
  end

  it "builds nary intent names in a worker Ractor" do
    expected = Plurimath::Math::Function::Nary.new.intent_names
    ractor = Ractor.new { Plurimath::Math::Function::Nary.new.intent_names }
    actual = ractor.respond_to?(:value) ? ractor.value : ractor.take

    expect(actual).to eq(expected)
    expect(actual).to be_frozen
  end
end
