# frozen_string_literal: true

require "spec_helper"

RSpec.describe Plurimath::Mathml::IntentGrammar do
  def parse(text)
    described_class.parse(text)
  end

  def expression(term, properties = [])
    described_class::Expression.new(term: term, properties: properties)
  end

  def term(kind, name)
    described_class::Term.new(kind: kind, name: name)
  end

  def application(name, arguments)
    described_class::Term.new(
      kind: :application,
      head: expression(term(:concept, name)),
      arguments: arguments,
    )
  end

  describe "self-property-list" do
    it "reads one property" do
      expect(parse(":function")).to eq(
        described_class::SelfPropertyList.new(properties: ["function"]),
      )
    end

    it "reads several properties in source order" do
      expect(parse(":literal:common")).to eq(
        described_class::SelfPropertyList.new(properties: %w[literal common]),
      )
    end

    it "accepts surrounding and separating whitespace" do
      expect(parse("  :pause-long  :use-argname\t")).to eq(
        described_class::SelfPropertyList.new(properties: %w[pause-long use-argname]),
      )
    end
  end

  describe "expressions" do
    it "reads a concept application with reference arguments" do
      arguments = [
        expression(term(:reference, "base")),
        expression(term(:reference, "exp")),
      ]

      expect(parse("power($base,$exp)")).to eq(
        expression(application("power", arguments)),
      )
    end

    it "reads a concept without arguments" do
      expect(parse("for-all")).to eq(expression(term(:concept, "for-all")))
    end

    it "reads literals as names starting with an underscore" do
      arguments = [
        expression(term(:literal, "_x")),
        expression(term(:literal, "_x_squared")),
      ]

      expect(parse("wibble(_x, _x_squared)")).to eq(
        expression(application("wibble", arguments)),
      )
    end

    it "reads numbers including negative and decimal ones" do
      arguments = [
        expression(term(:number, "2")),
        expression(term(:number, "-3.5")),
        expression(term(:number, "0")),
      ]

      expect(parse("f(2, -3.5, 0)")).to eq(
        expression(application("f", arguments)),
      )
    end

    it "reads an empty argument list" do
      expect(parse("f()")).to eq(expression(application("f", [])))
    end

    it "reads nested applications" do
      arguments = [
        expression(application("inner", [expression(term(:reference, "x"))])),
        expression(term(:reference, "y")),
      ]

      expect(parse("outer(inner($x), $y)")).to eq(
        expression(application("outer", arguments)),
      )
    end

    it "keeps unknown and custom concept names verbatim" do
      grammar = parse("custom-concept.name:prefix ($a, $b)")

      expect(grammar.term).to eq(
        described_class::Term.new(
          kind: :application,
          head: expression(term(:concept, "custom-concept.name"), ["prefix"]),
          arguments: [
            expression(term(:reference, "a")),
            expression(term(:reference, "b")),
          ],
        ),
      )
    end
  end

  describe "properties" do
    it "reads properties on a term before its arguments" do
      grammar = parse("f:prefix:suffix($x)")

      expect(grammar.term.head).to eq(
        expression(term(:concept, "f"), %w[prefix suffix]),
      )
      expect(grammar.properties).to eq([])
    end

    it "reads properties after an application on the enclosing expression" do
      grammar = parse("f($x):postfix")

      expect(grammar.properties).to eq(["postfix"])
      expect(grammar.term).to eq(
        application("f", [expression(term(:reference, "x"))]),
      )
    end

    it "reads properties on a reference head" do
      grammar = parse("$op:infix($x,$y)")

      expect(grammar.term.head).to eq(
        expression(term(:reference, "op"), ["infix"]),
      )
      expect(grammar.term.arguments.map { |arg| arg.term.name }).to eq(%w[x y])
    end

    it "allows whitespace before a property and before the argument list" do
      grammar = parse("f :prefix ($x, $y)")

      expect(grammar.term.head).to eq(
        expression(term(:concept, "f"), ["prefix"]),
      )
    end
  end

  describe "colon-prefixed concepts emitted by the intent writer" do
    it "reads a legacy concept application" do
      grammar = parse(":sum($l,$h,$naryand)")
      arguments = [
        expression(term(:reference, "l")),
        expression(term(:reference, "h")),
        expression(term(:reference, "naryand")),
      ]

      expect(grammar.term).to eq(application("sum", arguments))
    end

    it "reads the derivative template" do
      grammar = parse(":derivative(1,$f,x)")

      expect(grammar.term.head).to eq(expression(term(:concept, "derivative")))
      expect(grammar.term.arguments.map { |arg| arg.term.name })
        .to eq(["1", "f", "x"])
    end
  end

  describe "invalid values" do
    ["", "  ", "f(", "f($x,)", "f($x", "a b", "1.2.3", "f()x",
     ":foo(", "$", "$(", ":function($x) extra", "f($x))"].each do |text|
      it "returns nil for #{text.inspect}" do
        expect(parse(text)).to be_nil
      end
    end

    it "returns nil for non-string input" do
      expect(parse(nil)).to be_nil
      expect(parse(12)).to be_nil
    end
  end
end
