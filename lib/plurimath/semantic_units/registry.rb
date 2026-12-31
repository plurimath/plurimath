# frozen_string_literal: true

require "json"

module Plurimath
  module SemanticUnits
    # The pinned mapping registry: data/semantic-units/registry-v1.json.
    # Loaded once and deep-frozen so every engine reads the same data and
    # non-main Ractors can share it.
    module Registry
      PATH = File.expand_path("../../../data/semantic-units/registry-v1.json",
                              __dir__)

      DATA = Plurimath.shareable(JSON.parse(File.read(PATH)))

      module_function

      def data
        DATA
      end

      def schema
        DATA["schema"]
      end

      def units
        DATA["units"]
      end

      def prefixes
        DATA["prefixes"]
      end

      def quantities
        DATA["quantities"]
      end

      def dimensions
        DATA["dimensions"]
      end

      def dimension_order
        DATA["dimension_order"]
      end

      def dimension_vectors
        DATA["dimension_vectors"]
      end

      def dimension_defaults
        DATA["dimension_defaults"]
      end

      def base_dimensions
        DATA["base_dimensions"]
      end

      def uncertainty
        DATA["uncertainty"]
      end

      def typography
        DATA["typography"]
      end

      def intent
        DATA["intent"]
      end

      def openmath
        DATA["openmath"]
      end

      def openmath_cds
        DATA["openmath_cds"]
      end

      def unit_quantity_overrides
        DATA["unit_quantity_overrides"]
      end

      def unit(unitsml_id)
        units[unitsml_id]
      end

      def prefix(prefix_id)
        prefixes[prefix_id]
      end

      def quantity(quantity_id)
        quantities[quantity_id]
      end

      # Canonical dimension-vector key: entries in dimension order, joined
      # as "Dimension:power" pairs with commas. Both arguments are already
      # normalized (string keys, exact text powers, nonzero entries).
      def vector_key(vector)
        order = dimension_order
        vector.keys.sort_by { |key| order.index(key) || order.length }
          .map { |key| "#{key}:#{vector[key]}" }.join(",")
      end
    end
  end
end
