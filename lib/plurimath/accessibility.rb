# frozen_string_literal: true

module Plurimath
  # Accessibility handoff layer (plurimath#838): Presentation MathML with
  # MathML 4 intent annotations where derivable, and a speech/braille bridge.
  #
  # The default speech and braille generators are local and deterministic
  # (LocalSpeech, LocalBraille). An optional MathCAT-compatible external
  # engine can be selected with engine: :mathcat; engine: :auto prefers the
  # external engine when it is installed and falls back to the local
  # generator when it is absent. See docs/accessibility.adoc.
  module Accessibility
    autoload :LocalRenderer, "plurimath/accessibility/local_renderer"
    autoload :LocalSpeech, "plurimath/accessibility/local_speech"
    autoload :LocalBraille, "plurimath/accessibility/local_braille"
    autoload :MathcatEngine, "plurimath/accessibility/mathcat_engine"
    autoload :Vocabulary, "plurimath/accessibility/vocabulary"

    ENGINES = %i[local mathcat auto].freeze
    SPEECH_STYLES = %i[clearspeak].freeze
    BRAILLE_CODES = %i[nemeth ueb].freeze
    ENGINE_OPTIONS = %i[command speech_argv braille_argv].freeze

    module_function

    # Presentation MathML for assistive technology: a MathML 4 document
    # with `intent` annotations wherever the model derives them (intent: true
    # by default; pass intent: false to omit them). Other keyword options are
    # forwarded to Formula#to_mathml. +source+ is a Formula (or any Math
    # node) or +text+ together with its notation +type+.
    def mathml(source, type = nil, intent: true, **options)
      coerce_formula(source, type).to_mathml(intent: intent, **options)
    end

    # Deterministic ClearSpeak-style speech text for +source+ (a Formula, a
    # Math node, or text with notation +type+).
    #
    # engine: :local (default) uses the local generator; :mathcat invokes the
    # external MathCAT-compatible command and raises
    # Errors::AccessibilityEngineUnavailable when it is absent; :auto uses
    # MathCAT when installed and falls back to the local generator otherwise.
    # An engine instance (MathcatEngine) may be passed directly.
    def speech(source, type = nil, engine: :local, style: :clearspeak, **options)
      mode = normalize_engine(engine)
      engine_options = validate_engine_options(options)
      case mode
      when :local
        normalize_speech_style!(style)
        LocalSpeech.new(coerce_formula(source, type)).render
      when :mathcat
        adapter = MathcatEngine.new(**engine_options)
        adapter.speech(mathml(coerce_formula(source, type)), style: style)
      when :auto
        adapter = MathcatEngine.new(**engine_options)
        formula = coerce_formula(source, type)
        if adapter.available?
          adapter.speech(mathml(formula), style: style)
        else
          normalize_speech_style!(style)
          LocalSpeech.new(formula).render
        end
      else
        mode.speech(mathml(coerce_formula(source, type)), style: style)
      end
    end

    # Deterministic braille for +source+, defaulting to the local Nemeth-style
    # subset (code: :nemeth) or code: :ueb. engine: works as in .speech.
    def braille(source, type = nil, engine: :local, code: :nemeth, **options)
      mode = normalize_engine(engine)
      engine_options = validate_engine_options(options)
      case mode
      when :local
        braille_code = normalize_braille_code!(code)
        LocalBraille.new(coerce_formula(source, type), braille: braille_code)
          .render
      when :mathcat
        adapter = MathcatEngine.new(**engine_options)
        adapter.braille(mathml(coerce_formula(source, type)), code: code)
      when :auto
        adapter = MathcatEngine.new(**engine_options)
        formula = coerce_formula(source, type)
        if adapter.available?
          adapter.braille(mathml(formula), code: code)
        else
          braille_code = normalize_braille_code!(code)
          LocalBraille.new(formula, braille: braille_code).render
        end
      else
        mode.braille(mathml(coerce_formula(source, type)), code: code)
      end
    end

    # The engine mode names accepted by .speech and .braille.
    def engines
      ENGINES
    end

    # The engines that can run here, in a stable order: always :local, plus
    # :mathcat when its executable is found. Unknown engine options raise.
    def available_engines(**options)
      engine_options = validate_engine_options(options)
      list = [:local]
      list << MathcatEngine::NAME if MathcatEngine.new(**engine_options).available?
      list
    end

    # True when +engine+ can run here: :local and :auto always can; :mathcat
    # probes the executable named by command: (or PLURIMATH_MATHCAT / PATH).
    # Raises Errors::UnsupportedAccessibilityEngine for an unknown name.
    def engine_available?(engine, **options)
      return engine.available? if engine.is_a?(MathcatEngine)

      engine_options = validate_engine_options(options)
      mode = normalize_engine(engine)
      case mode
      when :local, :auto then true
      when :mathcat then MathcatEngine.new(**engine_options).available?
      end
    end

    def normalize_engine(engine)
      return engine if engine.is_a?(MathcatEngine)

      name = engine.to_s.downcase.to_sym
      return name if ENGINES.include?(name)

      raise Errors::UnsupportedAccessibilityEngine.new(engine, ENGINES)
    end

    def normalize_speech_style!(style)
      name = style.to_s.downcase.to_sym
      return name if SPEECH_STYLES.include?(name)

      raise Errors::UnsupportedAccessibilityOption.new(:style, style,
                                                       SPEECH_STYLES)
    end

    def normalize_braille_code!(code)
      name = code.to_s.downcase.to_sym
      return name if BRAILLE_CODES.include?(name)

      raise Errors::UnsupportedAccessibilityOption.new(:code, code,
                                                       BRAILLE_CODES)
    end

    def validate_engine_options(options)
      unknown = options.keys - ENGINE_OPTIONS
      unless unknown.empty?
        raise ArgumentError,
              "unknown accessibility options: #{unknown.map(&:inspect).join(', ')}"
      end

      options.slice(*ENGINE_OPTIONS)
    end

    def coerce_formula(source, type = nil)
      case source
      when Math::Formula
        source
      when Math::Core
        Math::Formula.new([source])
      when String
        Math.parse(source, type)
      else
        raise ArgumentError,
              "expected a Plurimath::Math::Formula, a Math node, or a String " \
              "with a notation type, got #{source.class}"
      end
    end
  end
end
