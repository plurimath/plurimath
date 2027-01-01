# frozen_string_literal: true

module Plurimath
  # The state a parse or render call runs with, other than global read-only
  # content (which every Ractor reads as frozen constants).
  #
  # A Context holds the configuration in effect plus the Runtime of the
  # Ractor it belongs to. Contexts are never shared between Ractors: a worker
  # Ractor receives the main Ractor's snapshot (Context.snapshot), which
  # carries only shareable values, and seeds its own Context from it.
  #
  # Context.current is the only dynamic scope in Plurimath: Context.with
  # binds a Context for the duration of a block (fiber-local), and outside
  # any block the Ractor's default Context applies.
  class Context
    autoload :Runtime, "plurimath/context/runtime"

    SCOPE_KEY = :plurimath_context_scope
    DEFAULT_KEY = :plurimath_default_context
    DEFAULT_LOCK = Mutex.new

    class << self
      # The Context in effect: the innermost Context.with binding, else the
      # Ractor's default Context.
      def current
        Thread.current[SCOPE_KEY] || default
      end

      def with(context)
        previous = Thread.current[SCOPE_KEY]
        Thread.current[SCOPE_KEY] = context
        yield context
      ensure
        Thread.current[SCOPE_KEY] = previous
      end

      # The Ractor's default Context: the main Ractor's is long-lived; a
      # worker's is seeded once from the published snapshot.
      def default
        if Plurimath.main_ractor?
          # The main Ractor's default is built once; the lock serializes
          # that creation and the unsynchronized read serves every later
          # caller. The OMML/MathML writer asks for the Context of every
          # element it creates, so taking the lock on each read was a
          # measurable part of the writer's time.
          @default || DEFAULT_LOCK.synchronize { @default ||= new }
        else
          Ractor.current[DEFAULT_KEY] ||= from_snapshot(snapshot)
        end
      end

      # Explicitly useful and safe sharing: publishes the main Ractor's
      # shareable state (configuration values and every frozen reference
      # table computed so far) for workers spawned afterwards.
      def publish_snapshot!
        return nil unless Plurimath.main_ractor?

        @snapshot = default.snapshot
        nil
      end

      def snapshot
        @snapshot
      end

      def from_snapshot(snapshot)
        new(
          Configuration.from_snapshot(snapshot&.dig(:configuration)),
          runtime: Runtime.new(references: snapshot&.dig(:references) || {}),
        )
      end
    end

    attr_reader :configuration, :runtime

    def initialize(configuration = nil, runtime: Runtime.new)
      @configuration = configuration || Configuration.new
      @runtime = runtime
    end

    # A Context that runs under +configuration+ on this Context's Runtime,
    # so scoped code keeps reading the same reference tables and XML state.
    def with_configuration(configuration)
      self.class.new(configuration, runtime: runtime)
    end

    def snapshot
      Plurimath.shareable(
        configuration: configuration.snapshot,
        references: runtime.references_for_snapshot,
      )
    end
  end
end
