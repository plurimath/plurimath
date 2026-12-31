# frozen_string_literal: true

Plurimath.load_mml
require "unitsml"

module Plurimath
  module SemanticUnits
    # Builds the semantic-units record (plurimath.semantic-units/1) from a
    # parsed Formula: the reported value, the unit expression (terms,
    # prefixes, UCUM code), the dimension vector, the quantity kind, the
    # scale, the uncertainty, the SI Brochure typography and the OpenMath /
    # MathML 4 intent annotations. Everything unresolved is listed under
    # "unmapped" instead of being guessed.
    module Mapper
      MULTIPLICATION_MARK = "⋅"
      SOLIDUS = "/"
      SCIENTIFIC_MULTIPLICATION_SIGN = "×"
      RULE = "SI Brochure 9th ed. 5.4.3; ISO 80000-1 7.1.3"

      module_function

      def record(input, type: nil, quantity_kind: nil)
        parts = extract(coerce_formula(input, type))
        unmapped = []
        unit_info = if parts[:unit_text]
                      build_unit(parts[:unit_text], unmapped)
                    end
        quantity = unit_info && unit_info["quantity"]
        dimension = build_dimension(quantity, unit_info, unmapped)
        kind = build_quantity_kind(unit_info, dimension, quantity_kind,
                                   unmapped)
        uncertainty = build_uncertainty(parts[:uncertainty], unmapped)
        if parts[:unit_recovery_failed]
          unmapped << {
            "field" => "unit",
            "id" => nil,
            "reason" => "unit read from presentation markup is a rendered " \
                        "formula; no UnitsML expression recovered",
          }
        end
        {
          "schema" => Plurimath::SemanticUnits::SCHEMA,
          "value" => parts[:value],
          "unit" => unit_info && unit_info["unit"],
          "dimension" => dimension,
          "quantity_kind" => kind,
          "prefixes" => unit_info ? unit_info["prefixes"] : [],
          "scale" => quantity ? quantity_scale(quantity) : nil,
          "uncertainty" => uncertainty,
          "typography" => build_typography(unit_info),
          "openmath" => {
            "accessors" => copy_refs(Registry.openmath["accessors"]),
          },
          "intent" => build_intent(unit_info, uncertainty),
          "unmapped" => unmapped,
        }
      end

      def coerce_formula(input, type)
        case input
        when Math::Formula then input
        when Math::Function::Unitsml, Math::Function::Uncertainty
          Math::Formula.new([input])
        when Plurimath::Unitsml then input.to_formula
        when String then Math.parse(input, type || :unitsml)
        else raise UnsupportedError.new(input.to_s, :semantic_units)
        end
      end

      def extract(formula)
        nodes = formula.value
        first = nodes.first
        if nodes.length == 1 && first.is_a?(Math::Function::Uncertainty)
          return uncertainty_parts(first)
        end
        if nodes.length == 2 && first.is_a?(Math::Number) &&
            nodes.last.is_a?(Math::Function::Uncertainty)
          return uncertainty_parts(nodes.last).merge(value: number_text(first))
        end
        if nodes.length == 1 && first.is_a?(Math::Function::Unitsml)
          return { unit_text: first.text }
        end
        if nodes.length == 2 && first.is_a?(Math::Number) &&
            nodes.last.is_a?(Math::Function::Unitsml)
          return { value: number_text(first), unit_text: nodes.last.text }
        end

        label = safe { formula.to_asciimath } || formula.class.name
        raise UnsupportedError.new(label.to_s, :semantic_units)
      end

      def uncertainty_parts(node)
        unit_text = uncertainty_unit_text(node)
        {
          value: number_text(node.value),
          uncertainty: node,
          unit_text: unit_text,
          unit_recovery_failed: !node.unit.nil? && unit_text.nil?,
        }
      end

      def uncertainty_unit_text(node)
        unit = node.unit
        return if unit.nil?
        return unit.text if unit.is_a?(Math::Function::Unitsml)

        recovered_unit_text(node)
      end

      # A unit read from presentation markup arrives as a rendered Formula.
      # The AsciiMath writer writes it inside the call as "unitsml(...)" only
      # when the unit round-trips through UnitsML, so that text recovers the
      # unit expression.
      def recovered_unit_text(node)
        writer = safe { node.to_asciimath(options: {}) }
        match = writer&.match(/"unitsml\(([^"]+)\)"/)
        candidate = match && match[1]
        return if candidate.nil? || candidate.empty?

        ::Unitsml.parse(candidate)
        candidate
      rescue StandardError
        nil
      end

      def build_unit(unit_text, unmapped)
        parsed = ::Unitsml.parse(unit_text)
        quantity = ::Unitsml::Quantity.new(value: 1, unit: parsed)
        terms = []
        prefixes = []
        records = []
        ucum_terms = []
        dimension_vector = Hash.new(0r)
        ::Unitsml::Compose::TermTree.each_leaf(parsed) do |leaf|
          case leaf
          when ::Unitsml::Unit
            records << leaf.unit_instance
            term = unit_term(leaf, unmapped)
            terms << term
            prefixes << term["prefix"] if term["prefix"]
            ucum_terms << ucum_term(leaf, term["power"])
          when ::Unitsml::Dimension
            term = dimension_term(leaf, unmapped)
            terms << term
            if term["base_dimension"]
              dimension_vector[term["base_dimension"]] +=
                Rational(term["power"])
            end
          end
        end
        {
          "unit" => {
            "text" => unit_text,
            "normalized" => safe { parsed.norm_text } || unit_text,
            "ucum" => compose_ucum(ucum_terms),
            "terms" => terms,
          },
          "quantity" => quantity,
          "prefixes" => prefixes.uniq { |prefix| prefix["id"] },
          "terms" => terms,
          "records" => records,
          "dimension_vector" => dimension_vector,
        }
      end

      def unit_term(leaf, unmapped)
        record = leaf.unit_instance
        unit_id = unitsml_identifier(record)
        reg = unit_id ? Registry.unit(unit_id) : nil
        openmath = reg && reg["openmath"]
        prefix = leaf.prefix ? prefix_record(leaf.prefix, unmapped) : nil
        unless openmath
          unmapped << {
            "field" => "unit.term",
            "id" => unit_id,
            "reason" => (reg && reg["openmath_unmapped"]) ||
              "no OpenMath units CD symbol mapped",
          }
        end
        {
          "kind" => "unit",
          "symbol" => leaf.unit_name,
          "unit_id" => unit_id,
          "nist_id" => safe { ::Unitsml::Utility.canonical_nist_id(record) },
          "name" => (reg && reg["name"]) || record_name(record),
          "prefix" => prefix,
          "power" => power_text(leaf.power_numerator),
          "openmath" => openmath&.dup,
          "openmath_legacy" => copy_refs_array(reg && reg["openmath_legacy"]),
        }
      end

      def dimension_term(leaf, unmapped)
        symbol = safe { leaf.dim_symbols.ascii } || leaf.dimension_name
        base_name, base = base_dimension_for(symbol)
        openmath = base && base["si_quantity"]
        unless openmath
          unmapped << {
            "field" => "unit.dimension_term",
            "id" => leaf.dimension_name,
            "reason" => "no SI base dimension mapped for #{symbol.inspect}",
          }
        end
        {
          "kind" => "dimension",
          "symbol" => symbol,
          "dimension_name" => leaf.dimension_name,
          "prefix" => nil,
          "power" => power_text(leaf.power_numerator),
          "base_dimension" => base_name,
          "openmath" => openmath&.dup,
          "openmath_legacy" => [],
        }
      end

      def base_dimension_for(symbol)
        Registry.base_dimensions.each do |name, entry|
          return [name, entry] if entry["symbol"] == symbol
        end
        [nil, nil]
      end

      def prefix_record(prefix, unmapped)
        record = safe { prefix.prefix_instance }
        prefix_id = unitsml_identifier(record)
        reg = prefix_id ? Registry.prefix(prefix_id) : nil
        openmath = reg && reg["openmath"]
        unless openmath
          unmapped << {
            "field" => "unit.prefix",
            "id" => prefix_id,
            "reason" => (reg && reg["unmapped_reason"]) ||
              "no OpenMath prefix CD symbol mapped",
          }
        end
        {
          "id" => prefix_id,
          "nist_id" => safe { prefix.id },
          "symbol" => safe { prefix.prefix_name },
          "name" => safe { prefix.name },
          "base" => safe { prefix.base },
          "power" => safe { prefix.power },
          "openmath" => openmath&.dup,
        }
      end

      def power_text(power_numerator)
        return "1" if power_numerator.nil?

        value = power_numerator
        value = value.value while value.is_a?(::Unitsml::Fenced)
        raw = safe { value.raw_value }.to_s
        raw = value.to_s if raw.empty?
        exponent_text(Rational(raw))
      rescue ArgumentError
        raw
      end

      def exponent_text(value)
        case value
        when Integer then value.to_s
        when Rational
          if value.denominator == 1
            value.numerator.to_s
          else
            "#{value.numerator}/#{value.denominator}"
          end
        else
          exponent_text(Rational(value.to_s))
        end
      end

      def build_dimension(quantity, unit_info, unmapped)
        return nil unless unit_info

        vector = dimension_vector(quantity, unit_info)
        vector = {} if vector.nil? && dimensionless_identity?(unit_info)
        if vector.nil?
          unmapped << {
            "field" => "dimension",
            "id" => unit_info["unit"]["text"],
            "reason" => "the unit expression has no determinate dimension vector",
          }
          return dimension_hash(nil, nil, nil, nil, nil, [])
        end
        key = vector.empty? ? "" : Registry.vector_key(vector)
        named = key.empty? ? nil : Registry.dimension_vectors[key]
        dim_id, unitsdb_id, name, openmath =
          resolve_dimension(named, safe { quantity.dimension_id })
        if key.empty?
          openmath = { "cd" => "SI_BaseQuantities", "name" => "one" }
        end
        base_quantities = base_quantities(vector)
        if openmath.nil?
          unmapped << {
            "field" => "dimension.openmath",
            "id" => dim_id || key,
            "reason" => (named && named["note"]) ||
              "no dimensions1 symbol mapped for this dimension vector",
          }
        end
        dimension_hash(vector, dim_id, unitsdb_id, name,
                       openmath, base_quantities)
      end

      def resolve_dimension(named, unitsdb_id)
        return named_dimension(named, unitsdb_id) if named

        record = unitsdb_dimension(unitsdb_id)
        return [nil, unitsdb_id, nil, nil] unless record

        [unitsml_identifier(record), unitsdb_id, safe { record.short }, nil]
      end

      def named_dimension(named, unitsdb_id)
        dim_id = named["dimension"]
        entry = Registry.dimensions[dim_id]
        if entry
          return [dim_id, entry["nist_id"] || unitsdb_id, entry["short"],
                  named["openmath"]]
        end
        record = unitsdb_dimension_by_unitsml(dim_id)
        return [dim_id, unitsdb_id, nil, named["openmath"]] unless record

        [dim_id, safe { record.id } || unitsdb_id, safe { record.short },
         named["openmath"]]
      end

      def dimension_hash(vector, unitsml_dim_id, unitsdb_id, name, openmath,
                         base_quantities)
        {
          "vector" => vector,
          "unitsml_id" => unitsml_dim_id,
          "unitsdb_id" => unitsdb_id,
          "name" => name,
          "openmath" => openmath&.dup,
          "base_quantities" => base_quantities,
          "openmath_function" => Registry.openmath["accessors"]["dim"].dup,
        }
      end

      def dimension_vector(quantity, unit_info)
        raw = safe { quantity.dimension_vector }
        vector = {}
        raw&.each do |dim, power|
          text = exponent_text(power)
          vector[dim.to_s] = text unless text == "0"
        end
        unit_info["dimension_vector"].each do |dim, power|
          vector[dim] = add_powers(vector[dim], exponent_text(power))
        end
        vector.delete_if { |_, power| power == "0" }
        vector = sort_vector(vector)
        raw.nil? && unit_info["dimension_vector"].empty? ? nil : vector
      end

      def add_powers(left, right)
        total = (left ? Rational(left) : 0r) + Rational(right)
        exponent_text(total)
      end

      def dimensionless_identity?(unit_info)
        terms = unit_info["terms"]
        !terms.empty? && terms.all? { |term| term["unit_id"] == "u:one" }
      end

      def sort_vector(vector)
        order = Registry.dimension_order
        vector.sort_by do |key, _|
          order.index(key) || order.length
        end.to_h
      end

      def base_quantities(vector)
        vector.filter_map do |dim, power|
          base = Registry.base_dimensions[dim]
          next unless base

          {
            "dimension" => dim,
            "power" => power,
            "openmath" => base["si_quantity"].dup,
          }
        end
      end

      def build_quantity_kind(unit_info, dimension, requested, unmapped)
        return requested_quantity_kind(requested, unmapped) if requested
        return nil unless unit_info

        terms = unit_info["terms"]
        if single_unit_term?(terms)
          unit_id = terms.first["unit_id"]
          override = Registry.unit_quantity_overrides[unit_id]
          if override
            quantity_id = override["quantity"]
            return nil unless quantity_id

            return quantity_kind_entry(quantity_id, "unit-override", false,
                                       unmapped)
          end
          primary = safe do
            ::Unitsml::QuantityKind.primary_for(unit_info["records"].first)
          end
          if primary
            quantity_id = unitsml_identifier(safe { primary.record })
            if quantity_id
              return quantity_kind_entry(quantity_id, "single-unit-primary",
                                         false, unmapped)
            end
          end
        end
        key = dimension_key(dimension)
        default = key && Registry.dimension_defaults[key]
        if default
          return quantity_kind_entry(default["quantity"], "dimension-default",
                                     default["ambiguous"], unmapped)
        end
        unmapped << {
          "field" => "quantity_kind",
          "id" => key || unit_info["unit"]["text"],
          "reason" => "no quantity kind resolved (no unit override, " \
                      "single-unit primary quantity, or dimension default)",
        }
        nil
      end

      def single_unit_term?(terms)
        terms.length == 1 && terms.first["kind"] == "unit" &&
          terms.first["power"] == "1"
      end

      def dimension_key(dimension)
        return nil unless dimension && dimension["vector"]
        return nil if dimension["vector"].empty?

        Registry.vector_key(dimension["vector"])
      end

      def requested_quantity_kind(requested, unmapped)
        kind = ::Unitsml::QuantityKind.resolve(requested)
        quantity_kind_entry(unitsml_identifier(kind.record), "requested",
                            false, unmapped)
      end

      def quantity_kind_entry(quantity_id, basis, ambiguous, unmapped)
        record = safe { ::Unitsml::Unitsdb.quantities.find_by_id(quantity_id) }
        nist_id = record && safe do
          record.identifiers.find { |i| i.type == "nist" }&.id
        end
        reg = Registry.quantity(quantity_id)
        openmath = reg && reg["openmath"]
        unless openmath
          unmapped << {
            "field" => "quantity_kind.openmath",
            "id" => quantity_id,
            "reason" => "no OpenMath quantity CD symbol mapped",
          }
        end
        {
          "unitsml_id" => quantity_id,
          "nist_id" => nist_id,
          "name" => record_name(record),
          "basis" => basis,
          "ambiguous" => ambiguous,
          "openmath" => openmath&.dup,
        }
      end

      def build_uncertainty(node, unmapped)
        return nil unless node

        category = node.category.to_s
        reg = Registry.uncertainty[category]
        openmath = reg && reg["openmath"]
        unless openmath
          unmapped << {
            "field" => "uncertainty.openmath",
            "id" => category,
            "reason" => "no OpenMath uncertainty CD symbol mapped",
          }
        end
        {
          "category" => category,
          "notation" => node.notation&.to_s,
          "magnitude" => number_text(node.magnitude),
          "coverage_factor" => number_text(node.coverage_factor),
          "coverage_probability" => number_text(node.coverage_probability),
          "lower" => number_text(node.lower),
          "upper" => number_text(node.upper),
          "interval_kind" => node.interval_kind&.to_s,
          "distribution" => node.distribution&.to_s,
          "marker" => safe { node.marker },
          "openmath" => openmath&.dup,
        }
      end

      def build_typography(unit_info)
        base = {
          "number_unit_spacing" => nil,
          "plane_angle_exception" => false,
          "prefix_attachment" => "none",
          "multiplication_mark" => MULTIPLICATION_MARK,
          "solidus" => SOLIDUS,
          "scientific_multiplication_sign" => SCIENTIFIC_MULTIPLICATION_SIGN,
          "rule" => RULE,
        }
        return base unless unit_info

        attached = Registry.typography["plane_angle_attached_symbols"] || []
        symbols = unit_info["terms"].select { |term| term["kind"] == "unit" }
          .map { |term| term["symbol"] }
        plane = !symbols.empty? && symbols.all? { |symbol| attached.include?(symbol) }
        base.merge(
          "number_unit_spacing" => plane ? "none" : "space",
          "plane_angle_exception" => plane,
        )
      end

      def build_intent(unit_info, uncertainty)
        {
          "unit_property" => unit_info ? ":unit" : nil,
          "uncertainty_marker" => uncertainty && uncertainty["marker"],
        }
      end

      def quantity_scale(quantity)
        scale = safe { quantity.scale }
        scale ? scale.to_s : "ratio"
      end

      def unitsml_identifier(record)
        return nil unless record

        identifier = safe do
          record.identifiers.find { |i| i.type == "unitsml" }
        end
        identifier&.id
      end

      def record_name(record)
        return nil unless record

        safe do
          english = record.names.find { |name| name.lang == "en" }
          english&.value
        end
      end

      def unitsdb_dimension(nist_id)
        return nil unless nist_id

        ::Unitsml::Unitsdb.dimensions.dimensions.find do |dim|
          safe { dim.id } == nist_id
        end
      end

      def unitsdb_dimension_by_unitsml(unitsml_dim_id)
        return nil unless unitsml_dim_id

        ::Unitsml::Unitsdb.dimensions.dimensions.find do |dim|
          safe do
            dim.identifiers.any? { |i| i.id == unitsml_dim_id }
          end
        end
      end

      def ucum_term(leaf, power)
        record = safe { leaf.unit_instance }
        code = ucum_code(record)
        return nil unless code

        prefix = leaf.prefix
        if prefix
          prefix_code = ucum_code(safe { prefix.prefix_instance })
          return nil unless prefix_code

          code = "#{prefix_code}#{code}"
        end
        return code if power.nil? || power == "1"
        return nil unless power.match?(/\A-?\d+\z/)

        "#{code}#{power}"
      end

      def ucum_code(record)
        return nil unless record

        identifier = safe do
          record.identifiers.find { |i| i.type == "ucum" }
        end
        if identifier&.id && !identifier.id.to_s.empty?
          return identifier.id.to_s
        end

        reference = safe do
          record.references.find { |r| r.authority == "ucum" }
        end
        code_from_uri(safe { reference.uri })
      end

      def code_from_uri(uri)
        return nil unless uri.is_a?(String) && uri.start_with?("ucum:")

        segments = uri.split(":")
        index = segments.index("code")
        return nil unless index

        code = segments[index + 1]
        code && !code.empty? ? code : nil
      end

      def compose_ucum(ucum_terms)
        return nil if ucum_terms.empty? || ucum_terms.any?(&:nil?)

        ucum_terms.join(".")
      end

      def copy_refs(hash)
        hash.transform_values(&:dup)
      end

      def copy_refs_array(refs)
        (refs || []).map(&:dup)
      end

      def number_text(node)
        return nil if node.nil?
        return node.value.to_s if node.is_a?(Math::Number)

        node.to_s
      end

      def safe
        yield
      rescue StandardError
        nil
      end
    end
  end
end
