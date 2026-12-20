# frozen_string_literal: true

module Plurimath
  # One XML element: a Moxml element with the conveniences the serializers
  # share. Text children read back as Strings, attributes round-trip with
  # the HTML entity decoding the serializers expect, and a small `locate`
  # covers the two path shapes the intent code uses.
  class XmlNode
    attr_reader :node

    def initialize(node)
      @node =
        if node.is_a?(String)
          Plurimath::Xml.remember_name(
            Plurimath::Xml.document.create_element(node), node
          )
        else
          node
        end
    end

    def self.parse(xml)
      new(Plurimath::Xml.context.parse(Plurimath::Xml.expand_entities(xml)).root).tap do |node|
        strip_attribute_prefixes(node.node)
      end
    end

    # Moxml keeps the xml: prefix on xml:id and xml:lang, which the
    # unitsml XML carries; the serializers write plain id and lang.
    def self.strip_attribute_prefixes(element)
      element.attributes.to_a.each do |attribute|
        qualified = attribute.qualified_name
        next unless qualified&.include?(":")

        element.remove_attribute(qualified)
        element[qualified.split(":", 2).last] = attribute.value
      end
      element.children.to_a.each do |child|
        strip_attribute_prefixes(child) if child.is_a?(Moxml::Element)
      end
      element
    end

    def ==(other)
      other.is_a?(XmlNode) && to_xml == other.to_xml
    end

    def [](attribute)
      key = attribute.to_s
      value = @node[key]
      return value unless value.nil?

      attribute = @node.attributes.find do |candidate|
        candidate.qualified_name == key
      end
      attribute&.value
    end

    def []=(attribute, value)
      @node[attribute.to_s] = Utility.html_entity_to_unicode(value.to_s)
    end

    def name
      Plurimath::Xml.remembered_name(@node) || @node.expanded_name
    end

    def name=(new_name)
      @node.name = new_name
      Plurimath::Xml.remember_name(@node, new_name)
    end

    def set_attr(attrs)
      attrs&.each { |key, value| self[key] = value }
      self
    end

    def remove_attr(attribute)
      @node.remove_attribute(attribute.to_s)
    end

    def <<(object)
      @node.add_child(child_node(object))
      self
    end

    def attributes
      @node.attribute_pairs.to_h
    end

    def attributes=(attr_hash = {})
      set_attr(attr_hash)
    end

    def xml_nodes
      @node
    end

    def nodes
      @node.children.map do |child|
        child.is_a?(Moxml::Element) ? self.class.new(child) : child.text
      end
    end

    def each(&block)
      nodes.each(&block)
    end

    def map(&block)
      nodes.map(&block)
    end

    def xml_node?
      true
    end

    def insert_in_nodes(index, element)
      child = child_node(element)
      children = @node.children.to_a
      if index >= children.size
        @node.add_child(child)
      else
        children[index].add_previous_sibling(child)
      end
      self
    end

    def locate(path)
      case path
      when %r{\A\*/([^/@]+)/(@[^/]+)\z}
        tag = Regexp.last_match(1)
        attr = Regexp.last_match(2).delete_prefix("@")
        elements.select { |node| node.name == tag }.filter_map { |node| node[attr] }
      when %r{\A\*/(@[^/]+)\z}
        attr = Regexp.last_match(1).delete_prefix("@")
        elements.filter_map { |node| node[attr] }
      else
        []
      end
    end

    def replace_nodes(nodes_array)
      @node.children = Array(nodes_array).flatten.filter_map { |item| child_node(item) }
      self
    end

    def is_xml_comment?
      @node.node_type == :comment
    end

    def to_xml(indent: nil)
      Plurimath::Xml.dump_node(self, indent)
    end

    private

    def elements
      nodes.grep(XmlNode)
    end

    def child_node(object)
      case object
      when XmlNode then object.node
      when String then Plurimath::Xml.document.create_text(object)
      else object
      end
    end
  end
end
