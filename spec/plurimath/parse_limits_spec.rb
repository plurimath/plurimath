# frozen_string_literal: true

require "spec_helper"
require "plurimath/evaluation_request"

# Bounded parsing: input that exhausts the Ruby stack is reported as a
# ParseError refusal instead of escaping as SystemStackError, and the
# serialized request limits refuse before doing the work.
RSpec.describe Plurimath::Math do
  # Deeper than any default Ruby stack reaches: the parser or the typed-model
  # build recurses until the stack guard raises, which Plurimath::Math.parse
  # reports as a ParseError.
  def stack_exhausting_depth
    10_000
  end

  def deep_asciimath
    depth = stack_exhausting_depth
    "#{'(' * depth}x#{')' * depth}"
  end

  def deep_html
    "#{'<i>' * stack_exhausting_depth}x"
  end

  describe "nesting beyond the Ruby stack" do
    it "reports deep AsciiMath nesting as ParseError, not SystemStackError" do
      expect { described_class.parse(deep_asciimath, :asciimath) }
        .to raise_error(Plurimath::Math::ParseError)
    end

    it "reports deep HTML nesting as ParseError, not SystemStackError" do
      expect { described_class.parse(deep_html, :html) }
        .to raise_error(Plurimath::Math::ParseError)
    end
  end

  describe "serialized evaluation request limits" do
    it "refuses an AST nested past the request depth cap" do
      ast = { "type" => "variable", "name" => "x" }
      70.times { ast = { "type" => "call", "name" => "abs", "argument" => ast } }
      request = JSON.generate("schema" => Plurimath::EvaluationRequest::SCHEMA, "ast" => ast)
      response = JSON.parse(Plurimath::EvaluationRequest.call(request))

      expect(response).to include("ok" => false)
      expect(response.dig("error", "code")).to eq("InvalidRequest")
    end

    it "refuses a quantity request over the binding cap" do
      bindings = (0..Plurimath::EvaluationRequest::Quantity::MAX_BINDINGS).to_h do |index|
        ["x#{index}", "1"]
      end
      request = JSON.generate(
        "schema" => Plurimath::EvaluationRequest::QUANTITY_SCHEMA,
        "ast" => { "type" => "variable", "name" => "x0" },
        "bindings" => bindings,
      )
      response = JSON.parse(Plurimath::EvaluationRequest.call(request))

      expect(response.dig("error", "code")).to eq("ResourceLimitError")
    end
  end
end
