# frozen_string_literal: true

require "spec_helper"
require "latexmath/entities"

RSpec.describe Plurimath::Entities do
  it "matches Latexmath::Entities tables and entity patterns" do
    expect(described_class::TABLE).to eq(Latexmath::Entities::TABLE)
    expect(described_class::ENTITY_PATTERN).to eq(Latexmath::Entities::ENTITY_PATTERN)
  end
end
