# Coverage instrumentation slows the CPU-bound parser specs, and the
# Windows runners are already ~30% slower per example than ubuntu. The
# ubuntu and macOS legs report coverage, so Windows skips it to stay
# under the CI leg time limit.
unless Gem.win_platform?
  require "simplecov"
  SimpleCov.start do
    add_filter "/spec/"
  end
end

require "bundler/setup"
require "plurimath"
require "rspec/matchers"
require "rspec/core"
require "canon/rspec_matchers"
require "json"

# lutaml-model's entry registers the autoload table: without it, a
# transitive partial load of the Lutaml::Model namespace (deep
# requires from the omml/canon chain) leaves Config unresolved.
require "lutaml/model"

Lutaml::Model::Config.configure do |config|
  config.xml_adapter_type = :moxml
end

RSpec.configure do |config|
  # Enable flags like --only-failures and --next-failure
  config.example_status_persistence_file_path = ".rspec_status"

  # Disable RSpec exposing methods globally on `Module` and `main`
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
end

def dump_xml_nodes(nodes)
  Plurimath::Math::Core.new.dump_xml_nodes(nodes)
end

def unicode_encode_entities(string = nil)
  # Implements pre-processing to convert Unicode characters to Unicode codes for Unicode::Parse class.
  remove_prefix(string)
  string = if string.include?("#") && !string.match?(/"([^"]*(#|&#x23;|\\\\eqno)[^"]*[^"]*|[^"]*(#|&#x23;|\\\\eqno)[^"]*[^"]*)"/)
             string = string.gsub(/✎\(.*(\#).*\)/) do |str|
               str.gsub("#", ":d:")
             end
             splitted = string.split("#")
             splitted[0] = splitted.first.gsub(":d:", "#")
             @splitted = splitted.last if splitted.count > 1
             splitted.first
           else
             string
           end
  string = HTMLEntities.new.encode(string, :hexadecimal)
  string = string.gsub(/\\u([\da-fA-F]{1,5})\w{0,5}/) { "&#x#{$1};" }
  string = string.gsub(/&#x2af7;.*&#x2af8;/, "")
  string = string.gsub("&#x26;", "&")
  string = string.gsub("&#x22;", "\"")
  string = string.gsub("\\\\", "\\")
  string.strip
end

def remove_prefix(string)
  string.delete_prefix!("1") || string.delete_prefix!("0")
  string
end

def unicodemath_tests
  file_content = File.read("submodules/unicodemath-tests/unicodemath_tests.yaml")
  YAML.safe_load(file_content, permitted_classes: [Time])["tests"]
end

# These UnicodeMath examples are expected to fail due to limitations.
UNICODEMATH_SKIPABLE_EXAMPLES = [33, 210, 211, 598, 599, 600, 601].freeze

def hp(*hash_values)
  hash_values.each do |hash_value|
    if hash_value.is_a?(Hash)

    end
  end
end
