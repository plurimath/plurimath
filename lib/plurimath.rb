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

  def mml_adapter(adapter)
    require "lutaml/model"
    require "mml"
    Mml::V4::Configuration.adapter = adapter unless Mml::V4::Configuration.adapter
  end

  # Loads mml. Called by the stages that parse or write XML through
  # lutaml-model (MathML, OMML, UnitsML).
  def load_mml
    return if @mml_loaded

    mml_adapter(nil)
    @mml_loaded = true
  end

  # Loads a stage gem's generated LutaML model once. lutaml 0.12.26-0.12.28
  # caches the UnknownTypeError failures raised for forward-referenced model
  # classes while the model file defines them and replays them after the
  # classes exist; clear the resolver cache once the model file is complete
  # (lutaml PR #1761).
  def load_typed_model(gem_name)
    @typed_models_loaded ||= {}
    return if @typed_models_loaded[gem_name]

    require "#{gem_name}/model"
    Lutaml::Model::GlobalContext.resolver.clear_all_caches
    @typed_models_loaded[gem_name] = true
  end

  def configuration
    @configuration ||= Configuration.new
  end

  def configure
    yield(configuration)
  end

  def with_configuration
    # Swap the global config to an isolated copy so block mutations are scoped.
    previous_configuration = configuration
    @configuration = previous_configuration.dup
    yield(configuration)
  ensure
    @configuration = previous_configuration
  end

  module_function :mml_adapter, :load_mml, :load_typed_model,
                  :configuration, :configure, :with_configuration
end
