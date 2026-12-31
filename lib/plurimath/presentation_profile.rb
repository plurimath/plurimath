# frozen_string_literal: true

module Plurimath
  # Proposed identifier semantics for #134. Selected per render; no global state.
  class PresentationProfile
    autoload :Projection, "plurimath/presentation_profile/projection"
    autoload :Layout, "plurimath/presentation_profile/layout"
    autoload :Tokens, "plurimath/presentation_profile/tokens"

    ALIASES = { "pi" => "π", "Pi" => "Π" }.freeze
    ROLES = %i[constant variable context_free_function].freeze
    THIN_SPACE = "0.1667em"
    # ISO 80000-1 7.1.3 / 7.2.1: binary operators carry thin spaces. The
    # tokens are matched against rendered MathML `mo` text; unary positions
    # are excluded by the token pass, not by this list.
    BINARY_OPERATORS = %w[
      + - − ± ∓ × · ÷ * / ⋅ ∗ ∖ = ≠ ≈ ≡ < > ≤ ≥ ∈ ∉ ⊂ ⊃ ⊆ ⊇ ∪ ∩ ∧ ∨ → ⇒ ⇔ ∝
    ].freeze
    ISO_80000_2_BINARY_SPACING = BINARY_OPERATORS.to_h do |token|
      [token, { lspace: THIN_SPACE, rspace: THIN_SPACE }.freeze]
    end.freeze
    # ISO 80000: variables are italic. The preset makes single-character
    # identifiers explicit so renderers without MathML Core's implicit
    # italic default (logifos) still typeset them italic.
    ISO_80000_2_FALLBACK_ITALICS = {
      upperroman: true,
      lowerroman: true,
      uppergreek: true,
      lowergreek: true,
    }.freeze
    # ISO 80000-2:2019, clause 2: the explicitly defined functions that do
    # not depend on the context are set upright (2-1 and Tables 9-16 and 20):
    # exponential and logarithmic (13), circular and hyperbolic (14), complex
    # (15), Heaviside (19.4) and special functions (20). Multi-letter names
    # are upright by the MathML identifier rule already; the single-letter
    # function symbols (F, E, Pi, Gamma, K, P, Y, H, L, T, U, J, N, I, S, C,
    # B, j, n, h) are the ones this list keeps upright when written as calls.
    ISO_80000_2_CONTEXT_FREE_FUNCTIONS = %w[
      exp log ln lg lb
      sin cos tan cot sec csc
      arcsin arccos arctan arccot arcsec arccsc
      sinh cosh tanh coth sech csch
      arsinh arcosh artanh arcoth arsech arcsch
      Re Im arg sgn
      H
      Γ ζ B Ei li Si S C erf erfc
      F E Π P Y L T U J N I K j n h Ai Bi
    ].freeze
    # ISO 80000-1 7.1.1 / 7.2.4: pi, e and the imaginary unit i are upright
    # constants. The quantifiers are fixed upright symbols. The same letters
    # remain available as variables through explicit `context:` overrides.
    DEFAULT_CONSTANTS = %w[pi π e i ∀ ∃].freeze
    private_constant :ALIASES, :ROLES, :THIN_SPACE, :BINARY_OPERATORS,
                     :ISO_80000_2_BINARY_SPACING,
                     :ISO_80000_2_FALLBACK_ITALICS, :DEFAULT_CONSTANTS

    def self.resolve(profile)
      return profile if profile.is_a?(self)
      if profile == :iso_80000_2
        return new(context_free_functions: ISO_80000_2_CONTEXT_FREE_FUNCTIONS,
                   fallback_italics: ISO_80000_2_FALLBACK_ITALICS,
                   function_spacing: :thin,
                   binary_operator_spacing: ISO_80000_2_BINARY_SPACING)
      end

      raise ArgumentError, "Unknown presentation profile: #{profile.inspect}"
    end

    attr_reader :layout

    def initialize(constants: DEFAULT_CONSTANTS, context_free_functions: %w[Pi Π F G H],
                   fallback_italics: {}, fraction_layout: nil, sum_limits: nil,
                   integral_limits: nil, symbols: {}, operator_spacing: {},
                   function_spacing: nil, binary_operator_spacing: {})
      @constants = constants.map { |name| normalize_name(name).dup.freeze }.uniq.freeze
      @functions = context_free_functions.map { |name| normalize_name(name).dup.freeze }.uniq.freeze
      @fallback_italics = normalize_fallback(fallback_italics)
      @layout = Layout.new(fraction_layout, sum_limits, integral_limits)
      @tokens = Tokens.new(symbols, operator_spacing,
                           function_spacing: function_spacing,
                           binary_spacing: binary_operator_spacing)
      freeze
    end

    def apply(formula, context: {})
      Projection.new(self, normalize_context(context)).call(formula)
    end

    def role(name, context, function_call: false, subscript: false)
      name = normalize_name(name)
      return context.fetch(name) if context.key?(name)
      # ISO 80000-1 7.1.2: a single-letter subscript denotes a quantity,
      # variable, or running number, so it is italic even when the same
      # letter is a declared upright constant (e.g. the imaginary unit i).
      return :variable if subscript && name.match?(/\A\p{L}\z/)
      return :constant if @constants.include?(name)
      return :context_free_function if function_call && @functions.include?(name)
    end

    def fallback_variant(name)
      # MathML's multi-character identifier rule precedes single-letter classes.
      return "normal" if name.length > 1 && name.match?(/\A\p{L}+\z/)

      category = case name
                 when /\A[A-Z]\z/ then :upperroman
                 when /\A[a-z]\z/ then :lowerroman
                 when /\A[\p{Greek}&&\p{Lu}]\z/ then :uppergreek
                 when /\A[\p{Greek}&&\p{Ll}]\z/ then :lowergreek
                 end
      return unless @fallback_italics.key?(category)

      @fallback_italics[category] ? "italic" : "normal"
    end

    def render_tokens(root, format)
      @tokens.apply(root, format)
    end

    # This belongs in the caller's Word settings part, never inside an equation.
    def to_omml_math_properties
      layout.to_omml_math_properties
    end

    private

    def normalize_fallback(settings)
      keys = %i[upperroman lowerroman uppergreek lowergreek]
      unless settings.is_a?(Hash) && (settings.keys - keys).empty? &&
          settings.values.all? { |value| value == true || value == false }
        raise ArgumentError, "fallback_italics requires character classes and boolean values"
      end

      settings.dup.freeze
    end


    def normalize_name(name)
      name = name.to_s
      ALIASES.fetch(name, name)
    end

    def normalize_context(context)
      raise ArgumentError, "context must be a Hash of identifier roles" unless context.is_a?(Hash)

      context.each_with_object({}) do |(name, role), roles|
        unless ROLES.include?(role)
          raise ArgumentError, "Unknown identifier role: #{role.inspect}"
        end

        name = normalize_name(name)
        if roles.key?(name) && roles[name] != role
          raise ArgumentError, "Conflicting roles for identifier: #{name.inspect}"
        end
        roles[name] = role
      end
    end
  end
end
