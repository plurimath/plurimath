# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Error do
  it "keeps InvalidTypeError under Plurimath::Error" do
    expect(Plurimath::Math::InvalidTypeError.ancestors).to include(described_class)
  end
end
