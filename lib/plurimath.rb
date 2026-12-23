# mml (and lutaml-model, moxml, leptris under it) is loaded on first
# MathML, OMML or UnitsML use; see Plurimath.load_mml.
autoload :Mml, "mml"
# Bundler evaluates a path or git lutaml-model gemspec, which requires
# lutaml/model/version and so defines Lutaml before this file runs. An
# autoload cannot replace a constant that already exists, and the rest of
# lutaml-model would then never load, so require it in that case.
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
  autoload :Asciimath, "plurimath/asciimath"
  autoload :Openmath, "plurimath/openmath"
  autoload :ContentMathml, "plurimath/content_mathml"
  autoload :Pma, "plurimath/pma"
  autoload :BaseNumberPrefix, "plurimath/base_number_prefix"
  autoload :Catalog, "plurimath/catalog"
  autoload :Cli, "plurimath/cli"
  autoload :Configuration, "plurimath/configuration"
  autoload :Deprecation, "plurimath/deprecation"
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
  autoload :ParseError, "plurimath/math"
  autoload :PresentationProfile, "plurimath/presentation_profile"
  autoload :InvalidTypeError, "plurimath/math"
  autoload :Math, "plurimath/math"
  autoload :Mathml, "plurimath/mathml"
  autoload :NumberFormatter, "plurimath/number_formatter"
  autoload :Omml, "plurimath/omml"
  autoload :UnicodeMath, "plurimath/unicode_math"
  autoload :Unitsml, "plurimath/unitsml"
  autoload :Utility, "plurimath/utility"
  autoload :Xml, "plurimath/xml"
  autoload :XmlHelper, "plurimath/xml_helper"
  autoload :XmlNode, "plurimath/xml_node"
  autoload :Version, "plurimath/version"

  # Deep-freezes +value+ so that it can be read from non-main Ractors.
  def self.shareable(value)
    defined?(Ractor) ? Ractor.make_shareable(value) : value
  end

  def main_ractor?
    !defined?(Ractor) || Ractor.current == Ractor.main
  end

  # Ruby < 3.4 cannot require from a non-main Ractor (RubyGems' activation
  # monitor is not shareable); workers then rely on the main Ractor having
  # preloaded dependencies via Plurimath.warm_for_ractors!.
  def require_dependency(path)
    if main_ractor? || RUBY_VERSION.split(".").map(&:to_i) >= [3, 4]
      require path
    end
    nil
  end

  # Preloads the parser/model stack on the main Ractor so non-main Ractors
  # on Ruby 3.2/3.3 can parse without calling require themselves.
  def warm_for_ractors!
    return self unless main_ractor?

    require_dependency "lutaml/model"
    load_mml
    %w[amath latexmath umath openmath omml unitsml].each do |name|
      require_dependency name
    end
    %w[amath latexmath umath].each { |gem_name| load_typed_model(gem_name) }
    [
      Asciimath, Latex, UnicodeMath, Html, Omml, Mathml, Unitsml, Pma,
      Openmath, ContentMathml, Math
    ]
    self
  end

  def mml_adapter(adapter)
    require_dependency "lutaml/model"
    require_dependency "mml"
    Mml::V4::Configuration.adapter = adapter unless Mml::V4::Configuration.adapter
  end

  # Loads mml. Called by the stages that parse or write XML through
  # lutaml-model (MathML, OMML, UnitsML).
  def load_mml
    if Ractor.current == Ractor.main
      return if @mml_loaded

      mml_adapter(nil)
      @mml_loaded = true
    else
      loaded = Ractor.current[:plurimath_mml_loaded]
      return if loaded

      mml_adapter(nil)
      Ractor.current[:plurimath_mml_loaded] = true
    end
  end

  # Loads a stage gem's generated LutaML model once. lutaml 0.12.26-0.12.28
  # caches the UnknownTypeError failures raised for forward-referenced model
  # classes while the model file defines them and replays them after the
  # classes exist; clear the resolver cache once the model file is complete
  # (lutaml PR #1761).
  def load_typed_model(gem_name)
    loaded =
      if Ractor.current == Ractor.main
        @typed_models_loaded ||= {}
      else
        Ractor.current[:plurimath_typed_models_loaded] ||= {}
      end
    return if loaded[gem_name]

    require_dependency "#{gem_name}/model"
    if Ractor.current == Ractor.main
      Lutaml::Model::GlobalContext.resolver.clear_all_caches
    end
    loaded[gem_name] = true
  end

  CONFIGURATION_OVERRIDE_KEY = :plurimath_configuration_override

  def publish_configuration_snapshot!
    return nil unless Ractor.current == Ractor.main

    config = @configuration
    return nil unless config

    @configuration_snapshot = config.snapshot
    nil
  end

  def configuration
    override = Thread.current[CONFIGURATION_OVERRIDE_KEY]
    return override if override

    if Ractor.current == Ractor.main
      @configuration ||= Configuration.new
    else
      Ractor.current[:plurimath_configuration] ||=
        Configuration.from_snapshot(@configuration_snapshot)
    end
  end

  def configure
    yield(configuration)
    publish_configuration_snapshot!
  end

  def with_configuration
    # Thread-local override: concurrent threads scope independently and never
    # swap the process-wide configuration.
    previous_override = Thread.current[CONFIGURATION_OVERRIDE_KEY]
    base = previous_override || configuration
    Thread.current[CONFIGURATION_OVERRIDE_KEY] = base.dup
    yield(Thread.current[CONFIGURATION_OVERRIDE_KEY])
  ensure
    Thread.current[CONFIGURATION_OVERRIDE_KEY] = previous_override
  end

  module_function :mml_adapter, :load_mml, :load_typed_model,
                  :configuration, :configure, :with_configuration,
                  :main_ractor?, :require_dependency, :warm_for_ractors!,
                  :publish_configuration_snapshot!
end
