# frozen_string_literal: true

require "yaml"

module Plurimath
  class Openmath
    # The pinned mapping from Plurimath model operators/symbols to OpenMath
    # standard content-dictionary symbols (data/openmath-cd-map.yml), aligned
    # with the MathML 4 Content MathML operator table and the official
    # OpenMath CDs. The Writer emits canonical symbols from this map; the
    # Converter resolves canonical and legacy spellings through it; the
    # binding table integration resolves each canonical symbol to the row
    # the openmath gem's shipped binding table carries its operation under.
    module CdMap
      SCHEMA = "plurimath-openmath-cd-map/1"
      DATA_PATH = File.expand_path("../../../data/openmath-cd-map.yml", __dir__).freeze

      module_function

      def load_data
        document = YAML.safe_load_file(DATA_PATH, aliases: false)
        unless document["schema"] == SCHEMA
          raise "plurimath: #{DATA_PATH}: schema is not #{SCHEMA}"
        end

        document
      end

      DATA = Plurimath.shareable(load_data)
      ENTRIES = DATA.fetch("entries")
      ALIASES = DATA.fetch("aliases")
      BINDING_KEYS = DATA.fetch("binding_keys")
      WRITER_SPELLINGS = DATA.fetch("writer_spellings", {})

      # operation name (the Writer/Converter semantic hook) => "cd/name"
      OPERATIONS = Plurimath.shareable(
        ENTRIES.each_with_object({}) do |(key, entry), map|
          map[entry.fetch("operation")] = key
        end,
      )

      # "kind/class name" => "cd/name", where kind is "function" or "symbol".
      CLASSES = Plurimath.shareable(
        ENTRIES.each_with_object({}) do |(key, entry), map|
          entry.fetch("classes", []).each do |klass|
            map["#{klass.fetch('kind')}/#{klass.fetch('name')}"] = key
          end
        end,
      )

      # The key ("cd/name") for an operation name, or nil.
      def operation_key(operation)
        OPERATIONS[operation.to_s]
      end

      def operation_pair(operation)
        key = operation_key(operation)
        key&.split("/", 2)
      end

      # The spelling the default writer emits for an operation: the pinned
      # compatibility spelling when one is recorded, else the canonical
      # symbol.
      def writer_pair(operation)
        key = WRITER_SPELLINGS[operation.to_s] || operation_key(operation)
        key&.split("/", 2)
      end

      # The canonical key for a model class (instance or class), or nil.
      def class_key(klass)
        klass = klass.class unless klass.is_a?(Class)
        short = klass.name.to_s.split("::").last
        kind = if klass <= Plurimath::Math::Symbols::Symbol
                 "symbol"
               else
                 "function"
               end
        CLASSES["#{kind}/#{short}"]
      rescue StandardError
        nil
      end

      # Whether the entry is a mapped model class.
      def mapped_class?(klass)
        !class_key(klass).nil?
      end

      # The canonical "cd/name" for a symbol name, resolving legacy aliases;
      # an unknown key returns nil.
      def canonical_key(dictionary, symbol_name)
        key = "#{dictionary}/#{symbol_name}"
        return ALIASES.fetch(key) if ALIASES.key?(key)
        return key if ENTRIES.key?(key)

        nil
      end

      # The entry hash for a canonical key (after alias resolution).
      def entry(dictionary, symbol_name)
        key = canonical_key(dictionary, symbol_name)
        key && ENTRIES.fetch(key)
      end

      # The row key the openmath gem's binding table carries the operation
      # under, or nil when the table binds nothing for the symbol. The
      # shipped table predates the canonical MathML 4 spellings; BINDING_KEYS
      # resolves those to the existing row.
      def binding_key(dictionary, symbol_name)
        key = canonical_key(dictionary, symbol_name) || "#{dictionary}/#{symbol_name}"
        candidate = BINDING_KEYS.fetch(key, key)
        table = ::Openmath::Evaluation::BindingTable.default
        candidate_cd, candidate_name = candidate.split("/", 2)
        table.lookup(candidate_cd, candidate_name) ? candidate : nil
      end

      # The canonical keys of every entry (for the drift report).
      def symbols
        ENTRIES.keys
      end

      # Drift against the pinned official CDs when the installed openmath gem
      # exposes Openmath::CD::Catalog; nil when that facility is unavailable.
      def drift
        return nil unless defined?(::Openmath::CD::Catalog)

        catalog = ::Openmath::CD::Catalog
        catalog.drift(symbols)
      end

      # Every catalogued Plurimath class not mapped to a standard CD symbol.
      def unmapped_classes
        Plurimath::Catalog.classes.reject { |klass| mapped_class?(klass) }
      end

      def report
        unmapped = unmapped_classes
        functions = unmapped.select { |klass| klass.catalog_kind == :function }
        symbols = unmapped.select { |klass| klass.catalog_kind == :symbol }
        {
          "schema" => "plurimath-openmath-cd-map-report/1",
          "entries" => ENTRIES.size,
          "mapped_classes" => CLASSES.size,
          "operations" => OPERATIONS.size,
          "unmapped" => {
            "total" => unmapped.size,
            "functions" => functions.map(&:name).sort,
            "symbols" => { "count" => symbols.size,
                           "classes" => symbols.map(&:name).sort },
          },
          "official_cd_drift" => drift,
        }
      end
    end
  end
end
