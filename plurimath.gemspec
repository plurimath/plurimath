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

  # Specify which files should be added to the gem when it is released.
  # The `git ls-files -z` loads the files in the RubyGem that have been added into git.
  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    `git ls-files -z`.split("\x0").reject do |f|
      f.match(%r{^(test|spec|features)/})
    end
  end
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
  spec.add_dependency "amath", ">= 0.2.2", "< 0.3"
  spec.add_dependency "bigdecimal"
  # the locale-symbol authority (rhoella-cldr 0.2.1's sealed 96-locale bake;
  # plurimath#649 — Plurimath MUST USE RHOELLA)
  spec.add_dependency "rhoella", ">= 0.2.2"
  spec.add_dependency "htmlentities"
  spec.add_dependency "latexmath", "~> 1.0"
  spec.add_dependency "umath", "~> 0.1"
  spec.add_dependency "lutaml-model", "~> 0.8.155"
  spec.add_dependency "mml", "~> 2.4.2"
  spec.add_dependency "omml", "~> 0.2.5"
  spec.add_dependency "openmath", "~> 0.2.1"
  spec.add_dependency "ostruct"
  spec.add_dependency "ox"
  spec.add_dependency "parsanol", "~> 1.3", ">= 1.3.116"
  spec.add_dependency "parslet"
  spec.add_dependency "thor"
  spec.add_dependency "unitsml", "~> 0.6.4"

  # nokogiri is used by the MathML specs only (spec/spec_helper.rb,
  # mathml_spec.rb); declared here so the suite resolves standalone —
  # lutaml-model 0.8.5x no longer carries it transitively.
  spec.add_development_dependency "nokogiri"
end
