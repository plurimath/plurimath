# frozen_string_literal: true

require "spec_helper"
require "yaml"
require "zlib"
require "support/omml_structure"

RSpec.describe Plurimath::Omml::WordHarness do
  let(:corpus_path) do
    File.expand_path("../../fixtures/omml/word_roundtrip.yml", __dir__)
  end
  let(:cases) { YAML.safe_load_file(corpus_path, aliases: false).fetch("cases") }
  let(:entries) do
    cases.map do |kase|
      formula = Plurimath::Math.parse(kase.fetch("input").dup,
                                      kase.fetch("format").to_sym)
      { "omml" => described_class.omml_for(formula,
                                           inline: kase["inline"] == true),
        "label" => kase.fetch("id") }
    end
  end
  let(:result) { described_class.round_trip(entries) }

  it "packs a three-part OOXML package whose document part parses strictly" do
    expect(result.fetch("parts").keys.sort).to eq(
      %w[[Content_Types].xml _rels/.rels word/document.xml],
    )
    expect { described_class.strict_parse(result.fetch("document_xml")) }
      .not_to raise_error
  end

  it "extracts every equation in document order with its display or inline root" do
    roots = result.fetch("equations").map { |equation| equation.fetch("root") }

    expect(roots.length).to eq(cases.length)
    expect(roots).to eq(
      cases.map { |kase| kase["inline"] ? "oMath" : "oMathPara" },
    )
  end

  it "keeps every equation namespace-well-formed and readable on its own" do
    result.fetch("equations").zip(entries).each do |equation, entry|
      expect(equation.fetch("namespace_violations")).to be_empty
      expect { described_class.strict_parse(equation.fetch("xml")) }
        .not_to raise_error
      direct = Plurimath::Math.parse(entry.fetch("omml").dup, :omml)
      expect(equation.fetch("formula")).to eq(direct)
      expect(OmmlStructure.violations(equation.fetch("xml"))).to eq([])
    end
  end

  it "reads the cases that state a lossless round trip back to the input formula" do
    lossless = cases.select { |kase| kase["roundtrip"] == "lossless" }

    expect(lossless.map { |kase| kase.fetch("id") }).to include("phantom-number")
    cases.zip(result.fetch("equations")).each do |kase, equation|
      next unless kase["roundtrip"] == "lossless"

      original = Plurimath::Math.parse(kase.fetch("input").dup,
                                       kase.fetch("format").to_sym)
      expect(equation.fetch("formula")).to eq(original)
    end
  end

  it "reads a hidden phantom from the package as the phantom it was" do
    kase, equation = cases.zip(result.fetch("equations")).find do |item, _|
      item.fetch("id") == "phantom-number"
    end
    expect(kase).not_to be_nil
    expect(equation.fetch("formula").value).to all(
      be_a(Plurimath::Math::Function::Phantom),
    )
  end

  it "writes an inline equation as a standalone m:oMath with its namespaces declared" do
    fragment = Plurimath::Math.parse("x^2", :asciimath).to_omml_fragment
    document = described_class.strict_parse(fragment)

    expect(fragment).to start_with('<m:oMath xmlns:m="')
    expect(fragment).to include('xmlns:w="')
    expect(document.root.name).to eq("oMath")
    expect(document.root.namespace_uri).to eq(described_class::MATH_NS)
    expect(OmmlStructure.violations(fragment)).to eq([])
  end

  it "keeps the inline fragment's content the same as the display oMath's" do
    formula = Plurimath::Math.parse("a + b", :asciimath)
    display = described_class.strict_parse(formula.to_omml)
    inline = described_class.strict_parse(formula.to_omml_fragment)
    display_math = display.xpath("//m:oMath",
                                 "m" => described_class::MATH_NS).first

    expect(display_math.element_children.map(&:name))
      .to eq(inline.root.element_children.map(&:name))
    expect(Plurimath::Math.parse(formula.to_omml_fragment, :omml))
      .to eq(Plurimath::Math.parse(formula.to_omml, :omml))
  end

  it "unpacks a package it packed and rejects a non-package" do
    package = described_class.build_docx(entries.first(1))
    parts = described_class.unpack(package)

    expect(parts.fetch(described_class::DOCUMENT_PART))
      .to eq(described_class.document_xml(entries.first(1)))
    expect { described_class.unpack("not a zip") }
      .to raise_error(described_class::Error, /no end of central directory/)
  end

  it "reads deflated entries, the compression a Word-saved package uses" do
    expected = {
      described_class::CONTENT_TYPES_PART => described_class.content_types_xml,
      described_class::ROOT_RELS_PART => described_class.root_relationships_xml,
      described_class::DOCUMENT_PART => described_class.document_xml(entries),
    }

    expect(described_class.unpack(deflated_package(expected))).to eq(expected)
  end

  def deflated_package(entries)
    body = +"".b
    central = +"".b
    entries.each do |name, content|
      local, directory = deflated_entry(name, content, body.bytesize)
      body << local
      central << directory
    end
    directory_offset = body.bytesize
    body << central
    body << [0x06054b50, 0, 0, entries.length, entries.length, central.bytesize,
             directory_offset, 0].pack("VvvvvVVv")
    body
  end

  def deflated_entry(name, content, offset)
    data = content.b
    name_bytes = name.b
    deflater = Zlib::Deflate.new(Zlib::DEFAULT_COMPRESSION, -Zlib::MAX_WBITS)
    compressed = deflater.deflate(data, Zlib::FINISH)
    crc = Zlib.crc32(data)
    local_fields = [0x04034b50, 20, 0x0800, 8, 0, 0x0021, crc, compressed.bytesize, data.bytesize, name_bytes.bytesize, 0]
    local = local_fields.pack("VvvvvvVVVvv") + name_bytes + compressed
    directory_fields = [0x02014b50, 20, 20, 0x0800, 8, 0, 0x0021, crc, compressed.bytesize, data.bytesize, name_bytes.bytesize, 0, 0, 0, 0, 0, offset]
    directory = directory_fields.pack("VvvvvvvVVVvvvvvVV") + name_bytes
    [local, directory]
  end
end
