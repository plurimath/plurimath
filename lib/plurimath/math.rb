# frozen_string_literal: true

module Plurimath
  module Math
    autoload :Core, "#{__dir__}/math/core"
    autoload :Compile, "#{__dir__}/math/compile"
    autoload :Evaluation, "#{__dir__}/math/evaluation"
    autoload :SemanticTree, "#{__dir__}/math/semantic_tree"
    autoload :Formula, "#{__dir__}/math/formula"
    autoload :ModelHelper, "#{__dir__}/math/model_helper"
    autoload :Function, "#{__dir__}/math/function"
    autoload :InvalidTypeError, "#{__dir__}/errors/invalid_type_error"
    autoload :MissingDependencyError,
             "#{__dir__}/errors/missing_dependency_error"
    autoload :Number, "#{__dir__}/math/number"
    autoload :ParseOptionError, "#{__dir__}/errors/parse_option_error"
    autoload :ParseError, "#{__dir__}/errors/parse_error"
    autoload :UnitsmlParseError, "#{__dir__}/errors/unitsml_parse_error"
    autoload :Renderer, "#{__dir__}/math/renderer"
    autoload :AmbiguousDecimalError, "#{__dir__}/errors/ambiguous_decimal_error"
    autoload :Symbols, "#{__dir__}/math/symbols"
    autoload :SymbolIndex, "#{__dir__}/math/symbol_index"
    autoload :SymbolTable, "#{__dir__}/math/symbol_table"

    VALID_TYPES = {
      omml: Omml,
      html: Html,
      latex: Latex,
      mathml: Mathml,
      unitsml: Unitsml,
      unicode: UnicodeMath,
      asciimath: Asciimath,
      pma: Pma,
      openmath: Plurimath::Openmath,
      content_mathml: Plurimath::ContentMathml,
      lean: Plurimath::Lean,
      metamath: Plurimath::Metamath,
      typst: Typst,    }.freeze
    # One minimal expression per notation for Plurimath.warm!. Each sample
    # exercises the notation's grammar and a nontrivial model node so the
    # first real conversion finds the parser, model classes and writer types
    # already loaded.
    WARM_SAMPLES = {
      omml: '<m:oMath xmlns:m="http://schemas.openxmlformats.org/' \
            'officeDocument/2006/math"><m:f><m:num><m:r><m:t>a' \
            "</m:t></m:r></m:num><m:den><m:r><m:t>b</m:t></m:r>" \
            "</m:den></m:f></m:oMath>",
      html: "&#x3b1;",
      latex: '\frac{a}{b} + \alpha',
      mathml: '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
              "<mfrac><mi>a</mi><mi>b</mi></mfrac></math>",
      unitsml: "m*s^-2",
      unicode: "x^2+1",
      asciimath: "x^2 + sqrt(y)",
      pma: "ustd(1.230, 0.004)",
      openmath: '<OMOBJ xmlns="http://www.openmath.org/OpenMath" ' \
                'version="2.0"><OMA><OMS cd="arith1" name="plus"/>' \
                "<OMI>1</OMI><OMI>2</OMI></OMA></OMOBJ>",
      content_mathml: '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
                      "<apply><plus/><cn>1</cn><cn>2</cn></apply></math>",
      lean: "theorem add_comm (a b : Nat) : a + b = b + a := by sorry",
      metamath: "$c wff |- $. $v ph ps $. $f wff ph $. $f wff ps $. " \
                "$a wff ( ph -> ps ) $. $p ax1 |- ( ph -> ps ) $= ? $.",
      typst: "x^2 + 1/2",
    }.freeze
    # Types Plurimath reads but has no writer for.
    INPUT_ONLY_TYPES = %i[pma].freeze
    SUPPORTED_PARSE_OPTIONS = %i[locale version].freeze
    VERSIONED_PARSE_TYPES = %i[openmath content_mathml].freeze
    LOCALIZED_PARSE_TYPES = %i[asciimath html latex unicode].freeze

    module_function

    # Parses +text+ of +type+ into a Formula. With +context:+ the call runs
    # inside that Plurimath::Context (else the current/default one).
    def parse(text, type, context: nil, **options)
      return Context.with(context) { parse(text, type, **options) } if context

      raise InvalidTypeError.new unless valid_type?(type)

      type = type.to_sym
      unknown_options = options.keys - SUPPORTED_PARSE_OPTIONS
      raise_unknown_parse_options!(unknown_options, type: type) unless unknown_options.empty?

      if options.key?(:locale) && !localized_parse_type?(type)
        raise_unsupported_parse_option!(type,
                                        :locale)
      end
      if options.key?(:version) && !VERSIONED_PARSE_TYPES.include?(type)
        raise_unsupported_parse_option!(type, :version)
      end
      options = normalize_parse_options(options)

      begin
        parse_with_configuration(text, type, options)
      rescue ParseError
        # Re-raise ParseError from lower layers unchanged to preserve specialized error types
        raise
      rescue SystemStackError, StandardError => e
        # Nesting that exhausts the Ruby stack while a grammar or the typed
        # model recurses is a resource refusal, not a crash.
        raise ParseError.from_error(text, type, e), cause: e
      end
    end

    # Parse +text+ of +type+ and render the resulting formula to a binary
    # image (:svg) through the render engine (:engine, default :logifos —
    # the optional `logifos` gem, which needs its library_path: and fonts:
    # options and supersedes the retired `lasem` gem). Parse options (e.g.
    # :locale) are routed to .parse; the rest go to Formula#render. Raises a
    # Plurimath::Errors rendering error (RenderingUnavailable,
    # UnsupportedRenderFormat, UnsupportedRenderEngine, or RenderingFailed)
    # when the engine is unavailable, the format is unsupported, or
    # rendering fails, and Plurimath::Math::ParseError when +text+ cannot
    # be parsed (raised during parsing, before rendering).
    def render(text, type, format: :svg, context: nil, **options)
      return Context.with(context) { render(text, type, format: format, **options) } if context

      parse_options = options.slice(*SUPPORTED_PARSE_OPTIONS)
      render_options = options.except(*SUPPORTED_PARSE_OPTIONS)
      parse(text, type, **parse_options).render(format: format, **render_options)
    end

    # True when image rendering is available with the default engine (the
    # `logifos` gem and its native library). Never raises. See
    # Renderer.available_engines for every engine that renders on this runtime.
    def render_available?
      Renderer.available?
    end

    def parse_with_configuration(text, type, options)
      return parse_formula(text, type, **options.slice(:version)) unless options.key?(:locale)

      Plurimath.with_configuration do |config|
        config.locale = options.fetch(:locale)
        parse_formula(text, type, **options.slice(:version))
      end
    end

    def parse_formula(text, type, **options)
      klass = klass_from_type(type)
      formula = klass.new(text, **options).to_formula
      # A unit on its own parses to a bare Unitsml node; wrap it so every
      # format returns a Formula.
      formula = Formula.new([formula]) unless formula.is_a?(Formula)
      formula.input_string = text
      formula
    end

    def klass_from_type(type_string_or_sym)
      VALID_TYPES[type_string_or_sym.to_sym]
    end

    def normalize_parse_options(options)
      return options unless options.key?(:locale)

      options.merge(
        locale: Formatter::SupportedLocales.key_for!(options.fetch(:locale)),
      )
    end

    def localized_parse_type?(type)
      LOCALIZED_PARSE_TYPES.include?(type)
    end

    def raise_unknown_parse_options!(options, type: nil)
      raise ParseOptionError.unknown_options(
        options,
        supported_options: VERSIONED_PARSE_TYPES.include?(type) ? %i[version] : %i[locale],
      )
    end

    def raise_unsupported_parse_option!(type, option)
      raise ParseOptionError.unsupported_options(
        type,
        [option],
        supported_types: option == :version ? VERSIONED_PARSE_TYPES : LOCALIZED_PARSE_TYPES,
      )
    end

    def valid_type?(type)
      (type.is_a?(::Symbol) || type.is_a?(String)) &&
        VALID_TYPES.key?(type.to_sym)
    end
  end
end
