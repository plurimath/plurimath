# frozen_string_literal: true

module Plurimath
  module Semantic
    # An immutable equivalence profile: the complete, explicit declaration of
    # which normalizations the engine may apply.
    #
    # No normalization happens unless a profile declares it:
    #
    # * +:structural+ - none. The model structure is compared after erasing
    #   non-semantic metadata (source text, layout and spacing options).
    # * +:alpha+ - semantic lowering plus binder alpha-equivalence: bound
    #   variable names are interchangeable (sum, prod, n-ary operators,
    #   integrals, limits, lambda expressions).
    # * +:ac+ - +:alpha+ plus associative/commutative canonical ordering for
    #   the declared operators (Operators::DEFAULT_AC by default).
    # * +:units+ - +:alpha+ plus UnitsML unit/dimension normalization.
    #
    # A custom profile combines the independent options directly:
    #
    #   Profile.new(alpha_equivalence: true,
    #               associative_commutative: ["+", "*", :union],
    #               units: true)
    class Profile
      RESOLVED_NAMES = %i[structural alpha ac units].freeze

      attr_reader :name, :associative, :commutative

      def self.resolve(profile)
        return profile if profile.is_a?(self)
        return named(profile.to_sym) if profile.is_a?(String) ||
          profile.is_a?(Symbol)

        raise ArgumentError,
              "unknown equivalence profile #{profile.inspect}; known: " \
              "#{RESOLVED_NAMES.map(&:inspect).join(', ')} or a " \
              "#{name.split('::').last} instance"
      end

      def self.named(key)
        NAMED.fetch(key) do
          raise ArgumentError,
                "unknown equivalence profile #{key.inspect}; known: " \
                "#{RESOLVED_NAMES.map(&:inspect).join(', ')}"
        end
      end

      def initialize(alpha_equivalence: false, associative_commutative: [],
                     associative: [], commutative: [], units: false,
                     name: nil)
        @name = name
        @alpha_equivalence = !!alpha_equivalence
        shared = Operators.normalize_config_names(associative_commutative)
        @associative =
          (shared + Operators.normalize_config_names(associative)).uniq.freeze
        @commutative =
          (shared + Operators.normalize_config_names(commutative)).uniq.freeze
        @units = !!units
        freeze
      end

      def alpha_equivalence?
        @alpha_equivalence
      end

      def units?
        @units
      end

      # True when the profile needs the precedence-parsed semantic term
      # rather than the raw model structure.
      def semantic?
        @alpha_equivalence || !@associative.empty? ||
          !@commutative.empty? || @units
      end

      def associative?(operator)
        @associative.include?(operator)
      end

      def commutative?(operator)
        @commutative.include?(operator)
      end

      # The assigned name for a named profile, "custom" otherwise.
      def label
        @name ? @name.to_s : "custom"
      end

      def to_h
        {
          "name" => @name&.to_s,
          "alpha_equivalence" => @alpha_equivalence,
          "associative" => @associative,
          "commutative" => @commutative,
          "units" => @units,
        }
      end

      def ==(other)
        other.is_a?(Profile) &&
          alpha_equivalence? == other.alpha_equivalence? &&
          associative == other.associative &&
          commutative == other.commutative &&
          units? == other.units?
      end
      alias eql? ==

      def hash
        [@alpha_equivalence, @associative, @commutative, @units].hash
      end

      STRUCTURAL = new(name: :structural)
      ALPHA = new(alpha_equivalence: true, name: :alpha)
      AC = new(alpha_equivalence: true,
               associative_commutative: Operators::DEFAULT_AC,
               name: :ac)
      UNITS = new(alpha_equivalence: true, units: true, name: :units)

      NAMED = {
        structural: STRUCTURAL,
        alpha: ALPHA,
        ac: AC,
        units: UNITS,
      }.freeze
    end
  end
end
