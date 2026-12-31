# frozen_string_literal: true

require "moxml"

module Plurimath
  # Plurimath's XML layer is Moxml directly: the serializers build their
  # MathML and OMML trees as Moxml elements in one Moxml context, and the
  # XML implementation is Moxml's own adapter choice (Moxml.configure).
  module Xml
    XML_ENTITIES = %w[amp lt gt quot apos].freeze
    INDENT_SENTINEL = "\uE000"
    # An & that does not start a character or entity reference.
    BARE_AMPERSAND = /&(?![A-Za-z][A-Za-z0-9]*;|#\d+;|#x[0-9A-Fa-f]+;)/

    module_function

    # Moxml expands only the XML built-in entities; MathML, OMML and the
    # embedded UnitsML XML also use named HTML entities (&nbsp;, &micro;).
    # Rewrite those as numeric character references before parsing. A bare
    # & in text (authored documents carry it) is escaped rather than left
    # to the engine, whose strict and recover lanes now drop or refuse it;
    # escaped, the character survives the parse as text.
    def expand_entities(xml)
      xml.gsub(/&([A-Za-z][A-Za-z0-9]+);/) do |reference|
        name = Regexp.last_match(1)
        next reference if XML_ENTITIES.include?(name)

        decoded = Utility.html_entity_to_unicode(reference)
        next reference if decoded == reference

        decoded.codepoints.map { |code| "&#x#{code.to_s(16)};" }.join
      end.gsub(BARE_AMPERSAND, "&amp;")
    end

    # The Moxml context, document and node-name map belong to the calling
    # Ractor's Context Runtime: a non-main Ractor cannot touch the main
    # Ractor's objects.
    def state
      Context.current.runtime.xml_state
    end

    def context
      state[:context] ||= Moxml.new
    end

    def document
      state_document(state)
    end

    # The writer creates every element and text node through these two: one
    # runtime lookup resolves the document and, for an element, records the
    # prefixed name the detached node carries until the tree is assembled.
    # Going through `document` and `remember_name` separately looked the
    # Ractor's XML state up three times per element.
    def create_element(name)
      state = self.state
      element = state_document(state).create_element(name)
      names = state[:names] ||= {}
      qualified = state[:qualified_names] ||= ObjectSpace::WeakMap.new
      qualified[element] = names[name] ||= -name
      element
    end

    def create_text(string)
      state_document(state).create_text(string)
    end

    def state_document(state)
      state[:document] ||= (state[:context] ||= Moxml.new).create_document
    end

    # A tree is built detached and declares its prefixes on the root, so a
    # prefixed element it creates is out of namespace scope until the tree
    # is assembled. Moxml reads only the local name in that state; remember
    # the name the serializer built instead.
    def qualified_names
      state[:qualified_names] ||= ObjectSpace::WeakMap.new
    end

    # WeakMap holds its values weakly as well as its keys, and the name is
    # usually a freshly interpolated string held by nothing else: a GC run
    # would collect it and the lookup would fall back to Moxml's local
    # name. The per-Ractor intern table keeps the one reference to every
    # name built in this Ractor.
    def remember_name(node, name)
      qualified_names[node] = intern_name(name)
      node
    end

    def remembered_name(node)
      qualified_names[node]
    end

    def intern_name(name)
      names = state[:names] ||= {}
      names[name] ||= -name
    end

    # Serializes an element (or an array of elements) as the serializers
    # expect: two-space indentation, self-closed empty elements, and a
    # trailing newline. `mixed_content: false` skips the mixed-content scan
    # when the caller knows its tree has no element with both text and
    # element children (the OMML writer's runs hold m:t text only).
    def dump(data, indent: nil, mixed_content: true)
      list = data.is_a?(Array) ? data.flatten : [data]
      list.map { |node| dump_node(node, indent, mixed_content: mixed_content) }.join
    end

    def dump_node(node, indent, mixed_content: true)
      element = node.is_a?(Plurimath::XmlNode) ? node.node : node
      width = indent || 2
      if mixed_content && mixed_content?(element)
        mixed_content_xml(element, width)
      else
        "#{element.to_xml(indent: width, expand_empty: false)}\n"
      end
    end

    # Whether the subtree holds an element with both text and element
    # children (the embedded UnitsML markup has one).
    def mixed_content?(element)
      text = false
      element_child = false
      element.children.each do |child|
        if child.is_a?(Moxml::Element)
          element_child = true
          return true if mixed_content?(child)
        elsif child.node_type == :text
          text = true
        end
      end
      text && element_child
    end

    # Moxml leaves a mixed-content subtree inline. Add whitespace around
    # element children temporarily, serialize, and restore, so the output
    # indents element children inside a mixed-content element.
    # A trailing empty text child (a suppressed table divider) also
    # suppresses the newline before the closing tag; a sentinel keeps
    # Moxml in inline mode for that element.

    def mixed_content_xml(element, width)
      inserted = []
      insert_indent(element, 0, width, inserted)
      xml = element.to_xml(indent: width, expand_empty: false)
      "#{xml.delete(INDENT_SENTINEL)}\n"
    ensure
      inserted.each(&:remove)
    end

    def insert_indent(element, depth, width, inserted)
      children = element.children.to_a
      pad = " " * (width * (depth + 1))
      element_children = children.grep(Moxml::Element)
      element_children.each do |child|
        marker = element.document.create_text("\n#{pad}")
        child.add_previous_sibling(marker)
        inserted << marker
        insert_indent(child, depth + 1, width, inserted)
      end
      if element_children.any? && empty_text?(children.last)
        sentinel = element.document.create_text(INDENT_SENTINEL)
        element.add_child(sentinel)
        inserted << sentinel
      end
      return unless children.last.is_a?(Moxml::Element)

      marker = element.document.create_text("\n#{' ' * (width * depth)}")
      element.add_child(marker)
      inserted << marker
    end

    def empty_text?(node)
      node.respond_to?(:node_type) && node.node_type == :text && node.text.empty?
    end
  end
end
