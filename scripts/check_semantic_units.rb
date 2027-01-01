#!/usr/bin/env ruby
# frozen_string_literal: true

# Checks the pinned semantic-units registry (plurimath#850) against the
# installed UnitsDB data and the installed openmath gem's content-dictionary
# data, then reports mapping coverage and the corpus shape.
#
#   bundle exec ruby scripts/check_semantic_units.rb
#
# Exit status 1 on an integrity failure: a mapping that references a symbol
# absent from its pinned OpenMath CD, a registry identifier absent from the
# installed UnitsDB data, a required pmquant / binding-table symbol missing
# from the openmath gem, or a malformed corpus.

require "digest"
require "json"
require "yaml"

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))
require "plurimath"

module CheckSemanticUnits
  REPO_ROOT = File.expand_path("..", __dir__)
  CORPUS_PATH = File.join(REPO_ROOT, "spec", "fixtures", "semantic-units",
                          "corpus-v1.json")
  REQUIRED_PMQUANT = %w[ustd uexp ucov value].freeze
  REQUIRED_ROW_KEYS = %w[id group type input].freeze
  REQUIRED_BINDINGS = [
    %w[arith1 times], %w[arith1 power],
    %w[pmquant ustd], %w[pmquant uexp], %w[pmquant ucov], %w[pmquant value]
  ].freeze

  module_function

  def call
    @errors = []
    @warnings = []
    registry = Plurimath::SemanticUnits::Registry.data
    header(registry)
    check_openmath_symbols(registry)
    check_openmath_gem(registry)
    unitsdb = load_unitsdb
    check_unitsdb_ids(registry, unitsdb)
    report_coverage(registry, unitsdb)
    report_corpus
    report_result
  end

  def header(registry)
    puts "semantic-units registry: #{registry['schema']} " \
         "(version #{registry['version']}, #{registry['generated']})"
    raise "registry schema mismatch" unless registry["schema"] ==
      Plurimath::SemanticUnits::REGISTRY_SCHEMA
  rescue RuntimeError => e
    @errors << e.message
  end

  def error(message)
    @errors << message
  end

  def warning(message)
    @warnings << message
  end

  # ---- OpenMath symbol references against the pinned CD symbol lists ----

  def openmath_refs(registry)
    refs = []
    collect = lambda do |source, ref|
      if ref.is_a?(Array)
        ref.each { |item| refs << [source, item] if item }
      elsif ref
        refs << [source, ref]
      end
    end
    registry["units"].each do |id, entry|
      collect.call("units.#{id}", entry["openmath"])
      entry["openmath_legacy"]&.each do |ref|
        collect.call("units.#{id}.legacy", ref)
      end
    end
    registry["prefixes"].each do |id, entry|
      collect.call("prefixes.#{id}", entry["openmath"])
    end
    registry["quantities"].each do |id, entry|
      collect.call("quantities.#{id}", entry["openmath"])
    end
    registry["dimensions"].each do |id, entry|
      collect.call("dimensions.#{id}", entry["openmath"])
    end
    registry["dimension_vectors"].each do |key, entry|
      collect.call("dimension_vectors.#{key}", entry["openmath"])
    end
    registry["base_dimensions"].each do |id, entry|
      collect.call("base_dimensions.#{id}", entry["si_quantity"])
    end
    registry["uncertainty"].each do |id, entry|
      collect.call("uncertainty.#{id}", entry["openmath"])
    end
    registry["openmath"]["accessors"].each do |id, ref|
      collect.call("openmath.accessors.#{id}", ref)
    end
    registry["openmath"]["operators"].each do |id, ref|
      collect.call("openmath.operators.#{id}", ref)
    end
    refs
  end

  def check_openmath_symbols(registry)
    cds = registry["openmath_cds"]
    refs = openmath_refs(registry)
    missing = 0
    refs.each do |source, ref|
      cd = cds[ref["cd"]]
      if cd.nil?
        error("#{source}: CD #{ref['cd']} is not pinned in openmath_cds")
        missing += 1
      elsif !cd["symbols"].include?(ref["name"])
        error("#{source}: #{ref['cd']}/#{ref['name']} is not a pinned " \
              "#{ref['cd']} symbol")
        missing += 1
      end
    end
    puts "OpenMath symbol references: #{refs.size} checked, #{missing} missing"
    status_counts = cds.values.group_by { |cd| cd["status"] }
      .transform_values(&:size)
    puts "pinned OpenMath CDs: #{cds.size} " \
         "(#{status_counts.map { |status, count| "#{status}: #{count}" }.join(', ')})"
  end

  # ---- the installed openmath gem: bundled pmquant CD and binding table ----

  def check_openmath_gem(registry)
    spec = Gem::Specification.find_by_name("openmath")
    gem_path = spec.full_gem_path
    data_dir = File.join(gem_path, "data")
    puts "openmath gem: #{spec.version} (#{gem_path})"
    bundled_cds = Dir.glob(File.join(data_dir, "*.ocd"))
      .map { |path| File.basename(path, ".ocd") }.sort
    puts "openmath gem bundled CDs: #{bundled_cds.join(', ')} " \
         "(other CDs are external and pinned by sha256)"
    check_pmquant_cd(registry, data_dir)
    check_binding_table(registry, data_dir)
  end

  def check_pmquant_cd(registry, data_dir)
    path = File.join(data_dir, "pmquant.ocd")
    unless File.file?(path)
      error("openmath gem data/pmquant.ocd is missing")
      return
    end
    source = File.read(path, encoding: "utf-8")
    symbols = source.scan(
      /<CDDefinition>\s*<Name>([^<]+)<\/Name>/,
    ).flatten.map(&:strip)
    pinned = registry["openmath_cds"]["pmquant"]
    digest = Digest::SHA256.hexdigest(source)
    if digest == pinned["sha256"]
      puts "pmquant CD: bundled data/pmquant.ocd sha256 matches pinned " \
           "(#{digest[0, 12]})"
    else
      warning("pmquant CD differs from the pinned 0.2.8 sha256 " \
              "(installed #{digest[0, 12]}, pinned #{pinned['sha256'][0, 12]}); " \
              "required symbols still checked")
    end
    missing_required = REQUIRED_PMQUANT - symbols
    unless missing_required.empty?
      error("openmath gem pmquant CD lacks required symbols: " \
            "#{missing_required.join(', ')}")
    end
    missing_pinned = pinned["symbols"] - symbols
    unless missing_pinned.empty?
      error("openmath gem pmquant CD lacks pinned registry symbols: " \
            "#{missing_pinned.join(', ')}")
    end
  end

  def check_binding_table(registry, data_dir)
    path = File.join(data_dir, "binding-table-1.yml")
    unless File.file?(path)
      error("openmath gem data/binding-table-1.yml is missing")
      return
    end
    table = YAML.safe_load_file(path, aliases: true)
    bindings = Array(table["bindings"]).map do |entry|
      "#{entry['cd']}/#{entry['name']}"
    end
    missing = REQUIRED_BINDINGS.map { |cd, name| "#{cd}/#{name}" } - bindings
    unless missing.empty?
      error("openmath gem binding table lacks: #{missing.join(', ')}")
    end
    arith1 = registry["openmath_cds"]["arith1"]["symbols"].map do |name|
      "arith1/#{name}"
    end
    missing_arith1 = arith1 - bindings
    unless missing_arith1.empty?
      error("openmath gem binding table lacks pinned arith1 symbols: " \
            "#{missing_arith1.join(', ')}")
    end
    puts "binding table: #{REQUIRED_BINDINGS.length} required " \
         "cd/symbol bindings checked"
  end

  # ---- UnitsDB data ----

  def load_unitsdb
    spec = Gem::Specification.find_by_name("unitsdb")
    data_dir = File.join(spec.full_gem_path, "data")
    puts "unitsdb gem: #{spec.version} (#{data_dir})"
    {
      "version" => spec.version.to_s,
      "units" => ids_and_nist(File.join(data_dir, "units.yaml"), "units"),
      "prefixes" => ids_and_nist(File.join(data_dir, "prefixes.yaml"),
                                 "prefixes"),
      "quantities" => ids_and_nist(File.join(data_dir, "quantities.yaml"),
                                   "quantities"),
      "dimensions" => ids_and_nist(File.join(data_dir, "dimensions.yaml"),
                                   "dimensions"),
    }
  end

  def ids_and_nist(path, key)
    data = YAML.safe_load_file(path, aliases: true)
    records = Array(data[key])
    ids = []
    nist = []
    records.each do |record|
      Array(record["identifiers"]).each do |identifier|
        ids << identifier["id"] if identifier["type"] == "unitsml"
        nist << identifier["id"] if identifier["type"] == "nist"
      end
    end
    { "count" => records.size, "ids" => ids, "nist" => nist }
  end

  def check_unitsdb_ids(registry, unitsdb)
    check_ids("units", registry["units"].keys, unitsdb["units"]["ids"])
    check_ids("prefixes", registry["prefixes"].keys,
              unitsdb["prefixes"]["ids"])
    check_ids("quantities", registry["quantities"].keys,
              unitsdb["quantities"]["ids"])
    check_ids("dimensions", registry["dimensions"].keys,
              unitsdb["dimensions"]["ids"])
    dimension_ids = unitsdb["dimensions"]["ids"]
    registry["dimension_vectors"].each do |key, entry|
      next unless entry["dimension"]

      unless dimension_ids.include?(entry["dimension"])
        error("dimension_vectors.#{key}: #{entry['dimension']} is not a " \
              "UnitsDB dimension id")
      end
    end
    quantity_ids = unitsdb["quantities"]["ids"]
    registry["dimension_defaults"].each do |key, entry|
      unless quantity_ids.include?(entry["quantity"])
        error("dimension_defaults.#{key}: #{entry['quantity']} is not a " \
              "UnitsDB quantity id")
      end
    end
    unit_ids = unitsdb["units"]["ids"]
    registry["unit_quantity_overrides"].each do |unit_id, entry|
      unless unit_ids.include?(unit_id)
        error("unit_quantity_overrides: #{unit_id} is not a UnitsDB unit id")
      end
      quantity_id = entry["quantity"]
      next if quantity_id.nil?

      unless quantity_ids.include?(quantity_id)
        error("unit_quantity_overrides.#{unit_id}: #{quantity_id} " \
              "is not a UnitsDB quantity id")
      end
    end
  end

  def check_ids(label, registry_ids, unitsdb_ids)
    missing = registry_ids - unitsdb_ids
    unless missing.empty?
      error("#{label}: registry ids absent from UnitsDB: #{missing.join(', ')}")
    end
  end

  # ---- coverage ----

  def report_coverage(registry, unitsdb)
    units_total = unitsdb["units"]["count"]
    units_mapped = registry["units"].size
    units_openmath = registry["units"].values.count { |u| u["openmath"] }
    puts "units: #{units_mapped} mapped / #{units_total} UnitsDB units " \
         "(#{units_total - units_mapped} unmapped); " \
         "#{units_openmath} with a canonical OpenMath symbol, " \
         "#{units_mapped - units_openmath} with legacy-only mappings"

    prefixes_total = unitsdb["prefixes"]["count"]
    prefixes_openmath = registry["prefixes"].values.count { |p| p["openmath"] }
    puts "prefixes: #{registry['prefixes'].size} pinned / #{prefixes_total} " \
         "UnitsDB prefixes (#{prefixes_openmath} with OpenMath, " \
         "#{prefixes_total - prefixes_openmath} unmapped)"
    reasons = registry["prefixes"].values.filter_map do |p|
      next if p["openmath"]

      [p["short"], p["unmapped_reason"]]
    end
    reasons.each do |short, reason|
      puts "  unmapped prefix #{short}: #{reason}"
    end

    quantities_total = unitsdb["quantities"]["count"]
    quantities_mapped = registry["quantities"].size
    puts "quantities: #{quantities_mapped} mapped / #{quantities_total} " \
         "UnitsDB quantities (#{quantities_total - quantities_mapped} unmapped)"

    dimensions_total = unitsdb["dimensions"]["count"]
    dimensions1 = registry["dimension_vectors"].values.count do |entry|
      entry["openmath"]
    end
    puts "dimensions: #{dimensions1} dimensions1 symbols mapped / " \
         "#{dimensions_total} UnitsDB dimensions; " \
         "#{registry['base_dimensions'].size} base dimension keys; " \
         "#{registry['dimension_defaults'].size} dimension quantity defaults"
    non_base = registry["base_dimensions"].reject do |_, entry|
      entry["si_quantity"]["cd"] == "SI_BaseQuantities"
    end.keys.join(", ")
    puts "base dimensions without an SI base quantity: #{non_base}"
  end

  # ---- corpus shape ----

  def report_corpus
    unless File.file?(CORPUS_PATH)
      error("corpus file missing: #{CORPUS_PATH}")
      return
    end
    corpus = JSON.parse(File.read(CORPUS_PATH))
    unless corpus["schema"] == "plurimath.semantic-units.corpus/1"
      error("corpus schema mismatch: #{corpus['schema'].inspect}")
    end
    rows = Array(corpus["rows"])
    ids = rows.map { |row| row["id"] }
    duplicates = ids.tally.select { |_, count| count > 1 }.keys
    error("corpus duplicate row ids: #{duplicates.join(', ')}") unless duplicates.empty?
    rows.each do |row|
      missing = REQUIRED_ROW_KEYS.reject { |key| row.key?(key) }
      unless missing.empty?
        error("corpus row #{row['id'].inspect} lacks #{missing.join(', ')}")
      end
      if !row.key?("expect") && !row.key?("error")
        error("corpus row #{row['id'].inspect} has neither expect nor error")
      end
    end
    groups = rows.group_by { |row| row["group"] }
    puts "corpus: #{rows.size} rows in #{groups.size} groups of " \
         "plurimath.semantic-units.corpus/1 " \
         "(#{groups.map { |group, list| "#{group}: #{list.size}" }.join(', ')})"
  end

  def report_result
    @warnings.each { |message| puts "warning: #{message}" }
    if @errors.empty?
      puts "OK: semantic-units registry checks passed"
    else
      @errors.each { |message| warn "error: #{message}" }
      warn "FAILED: #{@errors.length} semantic-units registry error(s)"
      exit 1
    end
  end
end

CheckSemanticUnits.call
