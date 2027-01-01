# frozen_string_literal: true

module Plurimath
  # The MRI native tier: the compiled extension (ext/plurimath_native,
  # built from the plurimath-rs crate through magnus) defines the transport
  # queries and the JSON requests on this module and on
  # Plurimath::Numeric::Native; this Ruby side only reports availability
  # and loads the extension on first use. Plurimath's own converters stay
  # pure Ruby: the native tier is an additive transport over plurimath-rs,
  # beside the explicit-path Plurimath::NativeKernel.
  module Native
    class << self
      # First call performs the lazy extension load: binding the engine
      # costs on startup, and `require "plurimath"` must stay cheap for
      # consumers that only configure up front.
      def available?
        load_extension == :loaded
      end

      def extension_loaded?
        load_extension == :loaded
      end

      private

      # rake-compiler installs the extension under the running Ruby's
      # version directory; a source install puts it on the load path flat.
      def load_extension
        return :loaded if respond_to?(:request_json)

        require "plurimath/#{RUBY_VERSION.split('.').take(2).join('.')}/plurimath_native"
        :loaded
      rescue LoadError
        require_flat_extension
      rescue StandardError => e
        raise unless ractor_unsafe?(e)

        :unavailable
      end

      def require_flat_extension
        require "plurimath/plurimath_native"
        :loaded
      rescue LoadError
        :unavailable
      end

      def ractor_unsafe?(error)
        (defined?(Ractor::IsolationError) &&
          error.is_a?(Ractor::IsolationError)) ||
          (defined?(Ractor::UnsafeError) &&
            error.is_a?(Ractor::UnsafeError))
      end
    end
  end

  # The namespace the extension defines the numeric transport in
  # (Plurimath::Numeric::Native: abi_version, engine_version,
  # evaluate_json). Declared before the extension loads so the first
  # reference to Plurimath::Numeric loads the extension the same way
  # Plurimath::Native does.
  module Numeric
    module Native
      class << self
        def available?
          Plurimath::Native.available?
        end
      end
    end
  end

  # The transport functions (abi_version, engine_version, request_json on
  # Plurimath::Native; abi_version, engine_version, evaluate_json on
  # Plurimath::Numeric::Native) exist once the extension loads, so the
  # first reference to either module loads it; a platform without the
  # extension reports unavailable.
  Native.available?
end
