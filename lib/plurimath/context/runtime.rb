# frozen_string_literal: true

module Plurimath
  class Context
    # The state that belongs to one Ractor: the configuration-independent
    # resources and caches.
    #
    # Global read-only content (#reference) is computed once, deep-frozen and
    # published to new workers through the Context snapshot. Tables that
    # resolve lazily (a SymbolTable loading symbol classes on first read, a
    # grammar's capture orders) and the Moxml resources stay per Ractor and
    # are never shared; Plurimath.warm_for_ractors! resolves the symbol
    # tables ahead of time and publishes them as references (#publish).
    class Runtime
      def initialize(references: {})
        @references = references
        @lazy = {}
        @derived = {}.compare_by_identity
        @loaded = {}
        @xml = {}
        @lock = Mutex.new
      end

      # A table derived from global read-only content: computed once on this
      # Ractor, deep-frozen, and (on the main Ractor) published to workers.
      # The block runs outside the lock; a concurrent first caller computes
      # the same value and the first one stored wins.
      def reference(key)
        stored = @lock.synchronize { @references[key] if @references.key?(key) }
        return stored if stored

        value = Plurimath.shareable(yield)
        stored = @lock.synchronize do
          @references.key?(key) ? @references[key] : (@references[key] = value)
        end
        Context.publish_snapshot! if Plurimath.main_ractor?
        stored
      end

      # A table that resolves lazily: the frozen table the main Ractor
      # published (#publish) when there is one, else a per-Ractor table.
      def table(key)
        cached = @lock.synchronize { @references.key?(key) ? @references[key] : @lazy[key] }
        return cached if cached

        value = yield
        @lock.synchronize { @lazy.key?(key) ? @lazy[key] : (@lazy[key] = value) }
      end

      # Freezes +value+ as the table for +key+ so that it can be shared.
      def publish(key, value)
        @lock.synchronize { @references[key] = Plurimath.shareable(value) }
        Context.publish_snapshot!
        nil
      end

      # The lazily filled state of +owner+ (a grammar artifact), identified
      # by object and never shared.
      def derived(owner)
        stored = @lock.synchronize { @derived[owner] }
        return stored if stored

        value = yield
        @lock.synchronize { @derived.key?(owner) ? @derived[owner] : (@derived[owner] = value) }
      end

      # The Moxml context, document and node-name map of this Ractor.
      def xml_state
        @xml
      end

      def loaded?(name)
        @lock.synchronize { !!@loaded[name] }
      end

      def loaded!(name)
        @lock.synchronize { @loaded[name] = true }
        nil
      end

      # Only what a snapshot may carry: the references that are shareable.
      def references_for_snapshot
        @lock.synchronize do
          @references.select { |_, value| !defined?(Ractor) || Ractor.shareable?(value) }
        end
      end
    end
  end
end
