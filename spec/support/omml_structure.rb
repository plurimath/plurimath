# frozen_string_literal: true

require "moxml"

# ECMA-376 Part 1, 22.1 (shared-math.xsd) structural rules for the OMML
# constructs in issue #841: m:func, m:limLow, m:limUpp, m:eqArr, m:m,
# m:phant, m:borderBox, and the m:r / m:rPr run properties they carry.
#
# The validator checks three things on a serialized OMML document:
#
# * namespace binding: every element resolves to the Math namespace
#   (m) or the WordprocessingML namespace (w). An unqualified element
#   (emitted without its prefix) resolves to nil and is reported.
# * child sequences: each element's child elements follow the schema
#   sequence, in order, with the schema's occurrence bounds.
# * attribute values: m:val values belong to the ST_* sets the schema
#   declares (ST_OnOff, ST_Style, ST_Script, ST_LimLoc, ST_MCJc, ST_YAlign).
module OmmlStructure
  MATH_NS = "http://schemas.openxmlformats.org/officeDocument/2006/math"
  WORD_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

  # Sequence slots: "name" once, "name?" at most once, "name*" zero or
  # more, "name+" one or more. Child names are local names in the Math
  # namespace; a WordprocessingML child carries its "w:" prefix.
  SEQUENCES = {
    "func" => %w[funcPr? fName e],
    "funcPr" => %w[ctrlPr?],
    "limLow" => %w[limLowPr? e lim],
    "limLowPr" => %w[ctrlPr?],
    "limUpp" => %w[limUppPr? e lim],
    "limUppPr" => %w[ctrlPr?],
    "eqArr" => %w[eqArrPr? e+],
    "eqArrPr" => %w[baseJc? maxDist? objDist? rSpRule? rSp? ctrlPr?],
    "m" => %w[mPr? mr+],
    "mPr" => %w[baseJc? plcHide? rSpRule? cGpRule? rSp? cSp? cGp? mcs? ctrlPr?],
    "mcs" => %w[mc+],
    "mc" => %w[mcPr?],
    "mcPr" => %w[count? mcJc?],
    "mr" => %w[e+],
    "phant" => %w[phantPr? e],
    "phantPr" => %w[show? zeroWid? zeroAsc? zeroDesc? transp? ctrlPr?],
    "borderBox" => %w[borderBoxPr? e],
    "borderBoxPr" => %w[
      hideTop? hideBot? hideLeft? hideRight? strikeH? strikeV?
      strikeBLTR? strikeTLBR? ctrlPr?
    ],
    "ctrlPr" => %w[w:rPr?],
    "rPr" => %w[lit? nor? scr? sty? brk? aln?],
  }.freeze

  # CT_R: the math run properties, then the WordprocessingML run
  # properties, then the run content. The content this library writes is
  # m:t text and (for a line break) w:br.
  RUN_HEAD = %w[rPr? w:rPr?].freeze
  RUN_CONTENT = %w[t w:br].freeze

  ST_ON_OFF = %w[on off 0 1 true false].freeze
  ST_STYLE = %w[p b i bi].freeze
  ST_SCRIPT = %w[
    roman script fraktur double-struck sans-serif monospace
  ].freeze
  ST_LIM_LOC = %w[undOvr subSup].freeze
  ST_MC_JC = %w[center inside left outside right].freeze
  ST_Y_ALIGN = %w[top center bottom].freeze
  ON_OFF_ELEMENTS = %w[
    show zeroWid zeroAsc zeroDesc transp hideTop hideBot hideLeft hideRight
    strikeH strikeV strikeBLTR strikeTLBR plcHide subHide supHide maxDist
    objDist
  ].freeze
  ATTRIBUTE_SETS = {
    "sty" => ST_STYLE, "scr" => ST_SCRIPT, "limLoc" => ST_LIM_LOC,
    "mcJc" => ST_MC_JC, "baseJc" => ST_Y_ALIGN
  }.freeze

  module_function

  # Returns the list of violations; an empty list is a conformant document.
  def violations(xml)
    document = Moxml.new.parse(xml)
    found = []
    walk(document.root) do |element|
      check_namespace(element, found)
      next unless element.namespace_uri == MATH_NS

      check_attributes(element, found)
      if element.name == "r"
        check_run(element, found)
      elsif SEQUENCES.key?(element.name)
        check_sequence(element, SEQUENCES.fetch(element.name), found)
      end
    end
    found
  rescue Moxml::ParseError => e
    ["strict: #{e.message}"]
  end

  def check_namespace(element, found)
    uri = element.namespace_uri
    return if [MATH_NS, WORD_NS].include?(uri)

    found << "namespace: #{element.name}: #{uri.inspect}"
  end

  def check_attributes(element, found)
    value = element["m:val"]
    if ON_OFF_ELEMENTS.include?(element.name)
      check_value(element, value, ST_ON_OFF, found)
    elsif ATTRIBUTE_SETS.key?(element.name)
      check_value(element, value, ATTRIBUTE_SETS.fetch(element.name), found)
    end
  end

  def check_value(element, value, allowed, found)
    return if value.nil? || allowed.include?(value)

    found << "attribute: #{element.name} m:val=#{value.inspect} not in #{allowed.inspect}"
  end

  def check_sequence(element, pattern, found)
    actual = child_names(element)
    return if matches?(actual, pattern)

    found << "sequence: #{element.name}: got #{actual.inspect}, expected #{pattern.inspect}"
  end

  def check_run(element, found)
    children = child_names(element)
    rest = children.dup
    RUN_HEAD.each do |slot|
      rest.shift if rest.first == slot.delete_suffix("?")
    end
    return if rest.all? { |name| RUN_CONTENT.include?(name) }

    found << "sequence: r: got #{children.inspect}, expected #{RUN_HEAD.inspect} then #{RUN_CONTENT.inspect}"
  end

  def child_names(element)
    element.element_children.map { |child| expanded_child_name(child) }
  end

  def expanded_child_name(child)
    return "w:#{child.name}" if child.namespace_uri == WORD_NS

    child.name
  end

  def matches?(actual, pattern)
    index = 0
    pattern.each do |slot|
      name, quantifier = slot_parts(slot)
      case quantifier
      when "?" then index += 1 if actual[index] == name
      when "*"
        index += 1 while actual[index] == name
      when "+"
        return false unless actual[index] == name

        index += 1 while actual[index] == name
      else
        return false unless actual[index] == name

        index += 1
      end
    end
    index == actual.length
  end

  def slot_parts(slot)
    quantifier = slot[-1] if %w[? * +].include?(slot[-1])
    [quantifier ? slot[0..-2] : slot, quantifier]
  end

  def walk(element, &block)
    yield element
    element.element_children.each { |child| walk(child, &block) }
  end
end
