# frozen_string_literal: true

module Plurimath
  class Asciimath
    # A bounded, thread-safe memo of successful parses for one Ractor.
    #
    # Entries hold the parse result — dialect L's bound attribute map from
    # Amath.parse_bound, or pma's Amath::Model::Document from
    # Amath.parse_model — keyed by everything the parse depends on (dialect,
    # decimal marker, engine, artifact path and the preprocessed text). A
    # hit skips the grammar: Mapper builds a fresh Formula from the cached
    # parse, so a caller that mutates its Formula cannot affect the cache or
    # another caller. Refusals are never stored: the parse raises to the
    # caller and leaves the cache unchanged.
    #
    # The cache is Ractor state owned by Context::Runtime (see
    # Parser#parse_cache) and is never published in a Context snapshot, so no
    # entry crosses a Ractor boundary.
    class ParseCache
      DEFAULT_CAPACITY = 256

      # +capacity+ 0 stores nothing: every fetch runs its block.
      def initialize(capacity = DEFAULT_CAPACITY)
        @capacity = capacity
        @entries = {}
        @lock = Mutex.new
      end

      attr_reader :capacity

      # The value stored for +key+, or the block's value after storing it.
      # A nil block value is returned but not stored. When the cache grows
      # past +capacity+ the least recently used entry is evicted.
      def fetch(key, capacity: @capacity)
        return yield if capacity <= 0

        cached = lookup(key)
        return cached unless cached.nil?

        value = yield
        store(key, value, capacity) unless value.nil?
        value
      end

      def size
        @lock.synchronize { @entries.size }
      end

      def clear
        @lock.synchronize { @entries.clear }
        nil
      end

      private

      # A hit marks the entry most recently used.
      def lookup(key)
        @lock.synchronize do
          return nil unless @entries.key?(key)

          @entries[key] = @entries.delete(key)
        end
      end

      def store(key, value, capacity)
        @lock.synchronize do
          @entries.delete(key)
          @entries[key] = value
          @entries.shift while @entries.size > capacity
        end
      end
    end
  end
end
