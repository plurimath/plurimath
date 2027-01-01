require_relative "lib/plurimath/version"

Gem::Specification.new do |spec|
  spec.name          = "plurimath"
  spec.version       = Plurimath::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "Converts LaTeX math into MathML."
  spec.description   = "Converts LaTeX math into MathML."
  spec.homepage      = "https://github.com/plurimath/plurimath"
  spec.license       = "BSD-2-Clause"

  spec.required_ruby_version = Gem::Requirement.new(">= 3.2.0")

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/plurimath/plurimath"
  spec.metadata["rubygems_mfa_required"] = "true"

  # What the gem reads at run time, the extension the ruby-platform gem
  # compiles on install, and the Rust manifests that build pins.
  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    native = Dir["ext/plurimath_native/src/**/*.rs"] +
      %w[ext/plurimath_native/Cargo.toml ext/plurimath_native/build.rs
         ext/plurimath_native/extconf.rb Cargo.toml Cargo.lock]
    tracked = `git ls-files -z`.split("\x0").reject do |f|
      f.match(%r{^(test|spec|features)/})
    end
    (tracked + native).uniq.select { |f| File.file?(f) }
  end
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
  # The Rust extension (ext/plurimath_native, magnus + rb-sys), built on
  # install; a platform without a Rust toolchain installs the pure-Ruby gem.
  spec.extensions = ["ext/plurimath_native/extconf.rb"]
  spec.add_dependency "amath", ">= 0.2.18", "< 0.3"
  spec.add_dependency "bigdecimal"
  # the locale-symbol authority (rhoella-cldr 0.2.1's sealed 96-locale bake;
  # plurimath#649 — Plurimath MUST USE RHOELLA)
  spec.add_dependency "rhoella", ">= 0.2.2"
  spec.add_dependency "htmlentities"
  spec.add_dependency "latexmath", "~> 1.0"
  spec.add_dependency "umath", "~> 0.1"
  spec.add_dependency "lutaml", "~> 0.12.53"
  # mml 2.4.23 keeps its XML adapter choice on the Mml::Context (mml#92):
  # older mml wrote the process-wide Lutaml::Model::Config.xml_adapter_type
  # when Plurimath.mml_adapter ran (plurimath#781).
  spec.add_dependency "mml", "~> 2.4.23"
  spec.add_dependency "omml", "~> 0.2.17"
  spec.add_dependency "openmath", "~> 0.2.8"
  spec.add_dependency "ostruct"
  spec.add_dependency "moxml", "~> 0.6.55"
  spec.add_dependency "parsanol", "~> 1.7"
  spec.add_dependency "parslet"
  spec.add_dependency "precono", "~> 0.1"
  # Required for the Rust extension
  spec.add_dependency "rb_sys", "~> 0.9.39"
  spec.add_dependency "thor"
  spec.add_dependency "unitsml", "~> 0.6.4"
end
