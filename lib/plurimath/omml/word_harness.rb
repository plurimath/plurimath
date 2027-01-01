# frozen_string_literal: true

require "moxml"
require "zlib"

module Plurimath
  class Omml
    # Packs Plurimath's OMML into the minimal WordprocessingML package
    # (`.docx`) Word opens, and reads back the equations of any `.docx`
    # (including one saved by Word) without a Word install.
    #
    # A Word document holds an equation as an `m:oMathPara` (display) or a
    # bare `m:oMath` (inline) child of a `w:p` paragraph. The equation
    # subtree carries its own namespace declarations (`to_omml` and
    # `to_omml_fragment` emit them), so a paragraph embeds the serialized
    # equation as it is. The package is three parts: the content types, the
    # package relationships, and `word/document.xml`.
    #
    # What this harness checks is the XML contract: the package unpacks,
    # the document part parses strictly as XML, every equation root binds
    # its prefixes to the Math and WordprocessingML namespaces, and reading
    # the equation back gives the model the same OMML reads without the
    # package around it. It does not run Word: see docs/omml-word.adoc for
    # what is and is not qualified.
    module WordHarness
      class Error < StandardError; end

      MATH_NS = "http://schemas.openxmlformats.org/officeDocument/2006/math"
      WORD_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
      RELATIONSHIP_NS =
        "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
      CONTENT_TYPES_NS =
        "http://schemas.openxmlformats.org/package/2006/content-types"
      PACKAGE_RELATIONSHIP_NS =
        "http://schemas.openxmlformats.org/package/2006/relationships"
      DOCUMENT_PART = "word/document.xml"
      CONTENT_TYPES_PART = "[Content_Types].xml"
      ROOT_RELS_PART = "_rels/.rels"
      # A fixed DOS timestamp (1980-01-01 00:00:00): the same entries always
      # produce the same package bytes.
      DOS_TIME = 0
      DOS_DATE = 0x0021
      NAMESPACES = { "m" => MATH_NS, "w" => WORD_NS }.freeze

      module_function

      # Builds a .docx around serialized equations. Each entry is a Hash
      # with "omml" (an `m:oMathPara` or `m:oMath` document, as `to_omml` and
      # `to_omml_fragment` return) and an optional "label" for the paragraph's
      # text.
      def build_docx(entries)
        pack(
          CONTENT_TYPES_PART => content_types_xml,
          ROOT_RELS_PART => root_relationships_xml,
          DOCUMENT_PART => document_xml(entries),
        )
      end

      def document_xml(entries)
        paragraphs = entries.each_with_index.map do |entry, index|
          label = entry["label"] || "Equation #{index + 1}"
          omml = entry.fetch("omml").to_s.strip
          "    <w:p><w:r><w:t xml:space=\"preserve\">#{escape_text(label)}" \
            "</w:t></w:r>#{omml}</w:p>"
        end
        <<~XML
          <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
          <w:document xmlns:w="#{WORD_NS}" xmlns:m="#{MATH_NS}" xmlns:r="#{RELATIONSHIP_NS}">
            <w:body>
          #{paragraphs.join("\n")}
              <w:sectPr/>
            </w:body>
          </w:document>
        XML
      end

      def content_types_xml
        <<~XML
          <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
          <Types xmlns="#{CONTENT_TYPES_NS}">
            <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
            <Default Extension="xml" ContentType="application/xml"/>
            <Override PartName="/#{DOCUMENT_PART}" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
          </Types>
        XML
      end

      def root_relationships_xml
        <<~XML
          <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
          <Relationships xmlns="#{PACKAGE_RELATIONSHIP_NS}">
            <Relationship Id="rId1" Type="#{RELATIONSHIP_NS}/officeDocument" Target="#{DOCUMENT_PART}"/>
          </Relationships>
        XML
      end

      # The equation roots of a document part, in document order: each
      # `m:oMathPara` and each `m:oMath` that is not inside one, as hashes
      # with "xml" (the root serialized with its namespaces declared),
      # "root" and "inline".
      def extract_equations(xml)
        document = strict_parse(xml)
        equations = []
        walk(document.root) do |element|
          next unless equation_root?(element)

          equations << {
            "xml" => standalone_xml(element),
            "root" => element.name,
            "inline" => element.name == "oMath",
          }
        end
        equations
      end

      # The elements of an XML document whose namespace is neither the Math
      # nor the WordprocessingML namespace, as messages. An unqualified
      # element in an equation subtree is reported with namespace nil.
      def namespace_violations(xml)
        document = strict_parse(xml)
        violations = []
        walk(document.root) do |element|
          uri = element.namespace_uri
          next if [MATH_NS, WORD_NS].include?(uri)

          violations << "#{element.name}: namespace #{uri.inspect}"
        end
        violations
      end

      # Parses with Moxml's strict lane; malformed XML or an undeclared
      # prefix raises Moxml::ParseError.
      def strict_parse(xml)
        Moxml.new.parse(xml)
      end

      # The OMML an equation is packed as: `to_omml` for a display equation
      # (an `m:oMathPara`) and `to_omml_fragment` for an inline one (an
      # `m:oMath`).
      def omml_for(formula, inline: false, display_style: nil, kwargs: {})
        method = inline ? :to_omml_fragment : :to_omml
        if display_style.nil?
          formula.public_send(method, **kwargs)
        else
          formula.public_send(method, display_style: display_style, **kwargs)
        end
      end

      # Builds the package around the entries and reads its equations back:
      # unpacks the parts, parses the document part strictly, extracts every
      # equation root, and returns each with its namespace violations and the
      # formula Plurimath reads from it.
      def round_trip(entries)
        package = build_docx(entries)
        parts = unpack(package)
        xml = parts.fetch(DOCUMENT_PART)
        equations = extract_equations(xml).map do |equation|
          equation.merge(
            "namespace_violations" => namespace_violations(equation["xml"]),
            "formula" => Plurimath::Math.parse(equation["xml"].dup, :omml),
          )
        end
        { "package" => package, "parts" => parts, "document_xml" => xml,
          "equations" => equations }
      end

      # Splits a package into its entries (name => bytes). Read and stored
      # entries are supported; a Word-saved .docx uses both.
      def unpack(bytes)
        data = bytes.b
        eocd = data.rindex([0x06054b50].pack("V"))
        raise Error, "not a zip archive: no end of central directory" unless eocd

        fields = data.byteslice(eocd, 22).unpack("VvvvvVVv")
        count = fields[4]
        cd_offset = fields[6]
        entries = {}
        position = cd_offset
        count.times do
          name, method, compressed_size, offset, position =
            central_entry(data, position)
          entries[name] = entry_payload(data, method, compressed_size, offset)
        end
        entries
      end

      # Packs entries (name => String) into a stored zip archive. Stored
      # entries need no compressor and Word reads them as any other package.
      def pack(entries)
        body = +"".b
        central = +"".b
        entries.each do |name, content|
          data = content.b
          name_bytes = name.b
          crc = Zlib.crc32(data)
          offset = body.bytesize
          body << local_header(crc, data.bytesize, name_bytes.bytesize)
          body << name_bytes << data
          central << central_header(name_bytes.bytesize, crc, data.bytesize,
                                    offset) << name_bytes
        end
        directory_offset = body.bytesize
        body << central
        body << [0x06054b50, 0, 0, entries.length, entries.length,
                 central.bytesize, directory_offset, 0].pack("VvvvvVVv")
        body
      end

      def local_header(crc, size, name_length)
        [0x04034b50, 20, 0x0800, 0, DOS_TIME, DOS_DATE, crc, size, size,
         name_length, 0].pack("VvvvvvVVVvv")
      end

      def central_header(name_length, crc, size, offset)
        [0x02014b50, 20, 20, 0x0800, 0, DOS_TIME, DOS_DATE, crc, size, size,
         name_length, 0, 0, 0, 0, 0, offset].pack("VvvvvvvVVVvvvvvVV")
      end

      def central_entry(data, position)
        fields = data.byteslice(position, 46).unpack("VvvvvvvVVVvvvvvVV")
        raise Error, "bad central directory signature" unless fields[0] == 0x02014b50

        name_length = fields[10]
        name = data.byteslice(position + 46, name_length)
        name.force_encoding(Encoding::UTF_8)
        next_position = position + 46 + name_length + fields[11] + fields[12]
        [name, fields[4], fields[8], fields[16], next_position]
      end

      def entry_payload(data, method, compressed_size, offset)
        header = data.byteslice(offset, 30).unpack("VvvvvvVVVvv")
        name_length = header[9]
        extra_length = header[10]
        start = offset + 30 + name_length + extra_length
        payload = data.byteslice(start, compressed_size)
        if method == 8
          payload = Zlib::Inflate.new(-Zlib::MAX_WBITS).inflate(payload)
        elsif method != 0
          raise Error, "unsupported zip compression method #{method}"
        end
        # A Word package's XML parts are UTF-8; a binary part stays binary.
        payload.force_encoding(Encoding::UTF_8)
        payload.valid_encoding? ? payload : payload.b
      end

      def equation_root?(element)
        return false unless element.namespace_uri == MATH_NS

        case element.name
        when "oMathPara" then true
        when "oMath"
          !(element.parent &&
            element.parent.name == "oMathPara" &&
            element.parent.namespace_uri == MATH_NS)
        else false
        end
      end

      def walk(element, &block)
        yield element
        element.element_children.each { |child| walk(child, &block) }
      end

      # Moxml serializes an element detached; when an ancestor held the
      # prefix declaration (a Word-saved document declares m and w on
      # w:document), the standalone copy needs them on its root to parse on
      # its own.
      def standalone_xml(element)
        xml = element.to_xml(indent: 2).strip
        missing = NAMESPACES.reject do |prefix, _|
          xml.match?(/\bxmlns:#{prefix}\s*=/)
        end
        return xml if missing.empty?

        declarations = missing.map do |prefix, uri|
          %( xmlns:#{prefix}="#{uri}")
        end.join
        xml.sub(/\A(<[A-Za-z_][\w:.-]*)/) { "#{Regexp.last_match(1)}#{declarations}" }
      end

      def escape_text(text)
        text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
      end
    end
  end
end
