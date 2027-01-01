# mml (and lutaml, moxml, leptris under it) is loaded on first
# MathML, OMML or UnitsML use; see Plurimath.load_mml.
autoload :Mml, "mml"
# The openmath gem (its LutaML model tree) is loaded on first OpenMath
# or Content MathML use, like mml. A namespace already defined by a
# partial dependency load needs its entrypoint.
if Object.const_defined?(:Openmath)
  require "openmath"
else
  autoload :Openmath, "openmath"
end
# Bundler evaluates a path or git lutaml gemspec, which requires
# lutaml/model/version and so defines Lutaml before this file runs. An
# autoload cannot replace a constant that already exists, and the rest of
# lutaml would then never load, so require it in that case.
if Object.const_defined?(:Lutaml)
  require "lutaml/model"
else
  autoload :Lutaml, "lutaml/model"
end
# Parsing and entity decoding belong to first use, like the stage models.
# A namespace already defined by a partial dependency load needs its
# entrypoint (autoload cannot replace it).
if Object.const_defined?(:Parslet)
  require "parslet"
else
  autoload :Parslet, "parslet"
end
if Object.const_defined?(:Parsanol)
  require "parsanol"
else
  autoload :Parsanol, "parsanol"
end
if Object.const_defined?(:HTMLEntities)
  require "htmlentities"
else
  autoload :HTMLEntities, "htmlentities"
end

# XML parsing and building run through Moxml; the adapter is Moxml's own
# configuration (Moxml.configure).

module Plurimath
  autoload :NativeKernel, "plurimath/native_kernel"
  autoload :Native, "plurimath/native"
  autoload :Numeric, "plurimath/native"
  autoload :Accessibility, "plurimath/accessibility"
  autoload :Asciimath, "plurimath/asciimath"
  autoload :Autoformalization, "plurimath/autoformalization"
  autoload :Openmath, "plurimath/openmath"
  autoload :ContentMathml, "plurimath/content_mathml"
  autoload :Pma, "plurimath/pma"
  autoload :BaseNumberPrefix, "plurimath/base_number_prefix"
  autoload :Catalog, "plurimath/catalog"
  autoload :Cli, "plurimath/cli"
  autoload :CompilationRequest, "plurimath/compilation_request"
  autoload :Configuration, "plurimath/configuration"
  autoload :Context, "plurimath/context"
  autoload :Deprecation, "plurimath/deprecation"
  autoload :Diagnostics, "plurimath/diagnostics"
  autoload :Documentation, "plurimath/documentation"
  autoload :Entities, "plurimath/entities"
  autoload :SymbolDocumentation, "plurimath/symbol_documentation"
  autoload :Error, "plurimath/errors/error"
  autoload :ConfigurationError, "plurimath/errors/configuration_error"
  autoload :DeprecationError, "plurimath/errors/deprecation_error"
  autoload :Errors, "plurimath/errors"
  autoload :Formatter, "plurimath/formatter"
  autoload :Html, "plurimath/html"
  autoload :Latex, "plurimath/latex"
  autoload :Lean, "plurimath/lean"
  autoload :ParseError, "plurimath/errors/parse_error"
  autoload :PresentationProfile, "plurimath/presentation_profile"
  autoload :SemanticUnits, "plurimath/semantic_units"
  autoload :Semantic, "plurimath/semantic"
  autoload :InvalidTypeError, "plurimath/errors/invalid_type_error"
  autoload :Math, "plurimath/math"
  autoload :Mathml, "plurimath/mathml"
  autoload :Metamath, "plurimath/metamath"
  autoload :NumberFormatter, "plurimath/number_formatter"
  autoload :PandocFilter, "plurimath/pandoc_filter"
  autoload :Omml, "plurimath/omml"
  autoload :Typst, "plurimath/typst"
  autoload :UnicodeMath, "plurimath/unicode_math"
  autoload :Unitsml, "plurimath/unitsml"
  autoload :Utility, "plurimath/utility"
  autoload :Xml, "plurimath/xml"
  autoload :XmlHelper, "plurimath/xml_helper"
  autoload :XmlNode, "plurimath/xml_node"

  # Deep-freezes +value+ so that it can be read from non-main Ractors.
  def self.shareable(value)
    defined?(Ractor) ? Ractor.make_shareable(value) : value
  end

  # Precono provider API: the frozen plurimath profile fragment and its
  # declared channels. A host aggregates them into a Precono::Registry.
  def self.precono_profile
    Diagnostics.profile
  end

  def self.precono_channels
    Diagnostics.channels
  end

  # Accessibility handoff (plurimath#838). Each method accepts a Formula (or
  # any Math node), or +text+ together with its notation +type+.
  #
  # to_accessible_mathml returns Presentation MathML for assistive
  # technology with MathML 4 `intent` annotations where derivable.
  def self.to_accessible_mathml(source, type = nil, **options)
    Accessibility.mathml(source, type, **options)
  end

  # to_speech returns deterministic ClearSpeak-style speech text from the
  # local generator (engine: :local), or from the optional MathCAT-compatible
  # external engine (engine: :mathcat, engine: :auto).
  def self.to_speech(source, type = nil, **options)
    Accessibility.speech(source, type, **options)
  end

  # to_braille returns deterministic Nemeth/UEB-style braille from the local
  # generator (engine: :local), or from the optional external engine.
  def self.to_braille(source, type = nil, **options)
    Accessibility.braille(source, type, **options)
  end

  def main_ractor?
    !defined?(Ractor) || Ractor.current == Ractor.main
  end

  # Ruby < 3.4 cannot require from a non-main Ractor (RubyGems' activation
  # monitor is not shareable); workers then rely on the main Ractor having
  # preloaded dependencies via Plurimath.warm_for_ractors!.
  WORKERS_CAN_REQUIRE = Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.4")

  def can_require?
    main_ractor? || WORKERS_CAN_REQUIRE
  end

  def require_dependency(path)
    require path if can_require?
    nil
  end

  # Preloads the grammars, model classes and writer types that +types+ names
  # (a notation name, or a list of them; nil means every notation in
  # Math::VALID_TYPES), by parsing one tiny expression per notation and
  # writing it to MathML once. Call it from a process pool's worker setup so
  # the one-time grammar compile, model require and LutaML type resolution
  # happen up front instead of inside the first real conversion.
  #
  # Warm-up is shared by later calls in the same process (Ractor); a
  # notation already warmed on this Ractor is skipped, so repeated calls are
  # cheap. A notation whose optional stage gem cannot be loaded is skipped
  # rather than raising. Returns self.
  def warm!(types: nil)
    names = (types.nil? ? Math::VALID_TYPES.keys : Array(types)).map do |type|
      raise InvalidTypeError.new unless Math.valid_type?(type)

      type.to_sym
    end
    runtime = Context.current.runtime
    names.each do |type|
      state = :"warm_#{type}"
      next if runtime.loaded?(state)

      # A stage gem that cannot be loaded (MissingDependencyError, a
      # ParseError, or a raw LoadError) makes the notation unavailable: skip
      # it without marking it warmed.
      begin
        Math.parse(Math::WARM_SAMPLES.fetch(type), type).to_mathml
      rescue Math::ParseError, LoadError
        next
      end
      runtime.loaded!(state)
    end
    self
  end

  # Preloads the parser/model stack on the main Ractor so non-main Ractors
  # on Ruby 3.2/3.3 can parse without calling require themselves, and
  # freezes the tables they would otherwise resolve lazily themselves.
  def warm_for_ractors!
    return self unless main_ractor?

    require_dependency "lutaml/model"
    load_mml
    Diagnostics.warm!
    %w[amath latexmath umath openmath omml unitsml].each do |name|
      require_dependency name
    end
    %w[amath latexmath umath].each { |gem_name| load_typed_model(gem_name) }
    [
      Asciimath, Latex, UnicodeMath, Html, Omml, Mathml, Unitsml, Pma,
      Asciimath::ParseCache,
      Openmath, ContentMathml, Math,
      # Accessibility handoff: load the generators, vocabulary and errors on
      # the main Ractor so worker Ractors can call to_speech/to_braille.
      Accessibility::LocalSpeech, Accessibility::LocalBraille,
      Accessibility::MathcatEngine, Accessibility::Vocabulary,
      Errors::AccessibilityEngineUnavailable,
      Errors::AccessibilityEngineFailed,
      Errors::UnsupportedAccessibilityEngine,
      Errors::UnsupportedAccessibilityOption,
      Typst, Typst::Constants, Typst::SymbolTable, Typst::Ast, Typst::Lexer,
      Typst::Parser, Typst::Mapper, Typst::Writer, Typst::ParseError,
      Typst::UnsupportedError
    ]
    %i[asciimath latex unicodemath mathml].each { |lang| Utility.publish_symbol_tables!(lang) }
    UnicodeMath::Mapper::Rules.candidate_rules(nil)
    Math::Function::Nary.new.intent_names
    self
  end

  # Chooses the XML adapter for the MathML work Plurimath does through mml.
  # The choice is mml's own (Mml::V4::Configuration.adapter=, applied through
  # Lutaml::Model::AdapterScope around mml's parsing and serialization); the
  # process-wide Lutaml::Model::Config.xml_adapter_type belongs to the host
  # application and is left as the host set it. An adapter the host already
  # chose for mml, or process-wide, is respected.
  def mml_adapter(adapter)
    require_dependency "lutaml/model"
    require_dependency "mml"
    Mml::V4::Configuration.adapter = adapter unless Mml::V4::Configuration.adapter
  end

  # Loads mml. Called by the stages that parse or write XML through
  # lutaml (MathML, OMML, UnitsML).
  def load_mml
    runtime = Context.current.runtime
    return if runtime.loaded?(:mml)

    mml_adapter(nil)
    runtime.loaded!(:mml)
  end

  # Loads a stage gem's generated LutaML model once. lutaml 0.12.26-0.12.28
  # caches the UnknownTypeError failures raised for forward-referenced model
  # classes while the model file defines them and replays them after the
  # classes exist; clear the resolver cache once the model file is complete
  # (lutaml PR #1761).
  def load_typed_model(gem_name)
    runtime = Context.current.runtime
    name = :"model_#{gem_name}"
    return if runtime.loaded?(name)

    require_dependency "#{gem_name}/model"
    if main_ractor?
      Lutaml::Model::GlobalContext.resolver.clear_all_caches
    end
    runtime.loaded!(name)
  end

  # The configuration in effect: the calling scope's (see
  # with_configuration), else the Ractor's default.
  def configuration
    Context.current.configuration
  end

  # The Context in effect for the calling scope (see Plurimath::Context).
  def context
    Context.current
  end

  # Runs the block with +context+ bound as the current Context.
  def with_context(context)
    Context.with(context) { yield(context) }
  end

  def configure
    result = yield(configuration)
    Context.publish_snapshot!
    result
  end

  # Runs the block under a copy of the configuration in effect. Concurrent
  # threads and fibers scope independently; the copy shares the Ractor's
  # reference tables and XML state.
  def with_configuration
    Context.with(Context.current.with_configuration(configuration.dup)) do |context|
      yield(context.configuration)
    end
  end

  def publish_configuration_snapshot!
    Context.publish_snapshot!
  end

  module_function :mml_adapter, :load_mml, :load_typed_model,
                  :configuration, :configure, :with_configuration,
                  :context, :with_context,
                  :main_ractor?, :can_require?, :require_dependency,
                  :warm!, :warm_for_ractors!,
                  :publish_configuration_snapshot!
end
