# frozen_string_literal: true

# Sweep successor profile. Measures every legacy corpus case and every
# renderer fixture row against the candidate, after the profiles the
# testsuite already holds are applied, and records under a new profile the
# expectations the candidate changes. The corpus stays frozen: a successor
# replaces only the named expectation of a frozen row.
#
# Run from the candidate with its bundle, against a clean committed candidate:
#   bundle exec ruby scripts/sweep_facade_successors.rb PROFILE OUTPUT.json [TESTSUITE]
# Never writes corpus/, fixtures/, provenance/, stages/ or generations/.
require "digest"
require "json"
require "open3"
require "pathname"
require "yaml"
require "plurimath"

profile, destination, testsuite = ARGV
abort "usage: #{$PROGRAM_NAME} PROFILE OUTPUT.json [TESTSUITE]" unless profile && destination && (2..3).cover?(ARGV.length)
abort "profile must be named like writer-fidelity-v1" unless /\A[a-z0-9]+(?:-[a-z0-9]+)*-v[1-9][0-9]*\z/.match?(profile)
candidate = File.realpath(Dir.pwd)
$LOAD_PATH.unshift(File.join(candidate, "spec"))
require File.join(candidate, "spec/support/shared_renderer_fixtures")
require File.join(candidate, "spec/support/shared_model_recipes")
root = File.realpath(testsuite || File.join(candidate, "submodules/plurimath-testsuite"))
loaded = File.realpath($LOADED_FEATURES.find { |path| path.end_with?("/plurimath.rb") })
abort "bundle does not load the candidate" unless loaded.start_with?("#{candidate}/")
git = lambda do |*args|
  output, error, status = Open3.capture3("git", "-C", candidate, *args)
  abort error unless status.success?
  output.strip
end
abort "candidate must be clean" unless git.call("status", "--porcelain", "--untracked-files=no").empty?
script = Pathname.new(File.expand_path(__FILE__)).relative_path_from(candidate).to_s
_, _, committed = Open3.capture3("git", "-C", candidate, "ls-files", "--error-unmatch", script)
abort "commit #{script} in the candidate first: the profile records its hash" unless committed.success?
Mml::V4::Configuration.adapter = :moxml
require File.join(root, "scripts/validate-facade-successors")
require File.join(root, "scripts/generate-corpus")

# The schema names the formats, targets and assertions a successor may replace:
# every target a corpus row records, since a writer change is not confined to
# three of them.
SUPERSEDABLE_FORMATS = %w[asciimath latex mathml omml].freeze
SUPERSEDABLE_TARGETS = %w[asciimath latex mathml omml unicodemath html].freeze
STRING_COMPARISONS = %w[eq eql be_xml_equivalent_to].freeze
CHECK_STEPS = %w[assert assert_refusal].freeze

module Sweep
  # The corpus call rows' options, built the way the conformance spec builds them.
  module CallOptions
    module_function

    def symbolize_keys(value)
      case value
      when Hash then value.to_h { |key, item| [key.to_sym, symbolize_keys(item)] }
      when Array then value.map { |item| symbolize_keys(item) }
      else value
      end
    end

    def build(call)
      args = symbolize_keys(call.fetch("args"))
      case call.fetch("method")
      when "number_formatter" then { formatter: Plurimath::Formatter::Standard.new(**args) }
      when "unitsml" then { unitsml: args }
      else raise "unsupported call #{call.inspect}"
      end
    end
  end

  # The two decode boundaries that read the spec's own helpers
  # (spec/plurimath/mathml/utility_spec.rb, spec/plurimath/omml/utility_spec.rb).
  class DecodeContext
    def parse_mathml(body)
      Plurimath::Mathml::Parser.new("<math xmlns=\"http://www.w3.org/1998/Math/MathML\">#{body}</math>").parse
    end

    def parse_omml(body)
      wrapper = "<m:oMathPara xmlns:m=\"http://schemas.openxmlformats.org/officeDocument/2006/math\">"
      Plurimath::Omml::Parser.new("#{wrapper}<m:oMath>#{body}</m:oMath></m:oMathPara>").parse
    end
  end

  # A parser fixture's model_equal observation records the tree a parser built
  # as a constructor recipe. The candidate's tree is written as the same kind
  # of recipe so a reader change's model successor can be recorded.
  module ModelRecipe
    KEYWORD_PARAMETERS = %i[key keyrest].freeze

    module_function

    def build(value)
      case value
      when Plurimath::Math::Core then node(value)
      when NilClass, TrueClass, FalseClass, String, Integer, Float
        { "kind" => "literal", "value" => value }
      when Symbol then { "kind" => "symbol", "value" => value.to_s }
      when Array then { "kind" => "array", "items" => value.map { |item| build(item) } }
      when Hash
        { "kind" => "map",
          "entries" => value.map do |key, item|
            { "key" => build(key), "value" => build(item) }
          end }
      else
        raise "unsupported model recipe value #{value.class}"
      end
    end

    def node(value)
      klass = value.class
      variables = value.variables
      positional = []
      keywords = {}
      klass.instance_method(:initialize).parameters.each do |kind, name|
        next if kind == :block || name == :lutaml_register

        variable = ivar_for(name)
        next unless variables.include?(variable)

        if KEYWORD_PARAMETERS.include?(kind)
          keywords[name] = value.get(variable)
        else
          positional << value.get(variable)
        end
      end
      {
        "kind" => "constructor",
        "class" => klass.name.delete_prefix("Plurimath::"),
        "args" => positional.map { |item| build(item) },
        "kwargs" => {
          "kind" => "map",
          "entries" => keywords.map do |key, item|
            { "key" => { "kind" => "symbol", "value" => key.to_s },
              "value" => build(item) }
          end,
        },
      }
    end

    def ivar_for(name)
      case name
      when :sym then :@value
      when :display_style then :@displaystyle
      else :"@#{name}"
      end
    end
  end

  # What a comparison still holds, read the way spec/support/shared_renderer_examples.rb
  # reads it. Only the three string equalities may be replaced by a successor.
  module RendererCheck
    module_function

    def satisfied?(observed, expected, comparison)
      case comparison
      when "eq", "eql" then observed == expected
      when "be_xml_equivalent_to" then xml_equivalent?(observed, expected)
      when "not_eq", "not_eql" then observed != expected
      when "match" then observed.match?(Regexp.new(expected))
      when "be_empty" then observed.empty?
      when "not_be_nil" then !observed.nil?
      when "include" then observed.include?(expected)
      when "not_include" then !observed.include?(expected)
      when "start_with" then observed.start_with?(expected)
      when "not_start_with" then !observed.start_with?(expected)
      when "end_with" then observed.end_with?(expected)
      when "not_end_with" then !observed.end_with?(expected)
      when "model_class" then observed.is_a?(SharedModelRecipes.model_class(expected))
      when "not_model_class" then !observed.is_a?(SharedModelRecipes.model_class(expected))
      when "text_kind" then observed.is_a?(String)
      when "roundtrip_model_eq" then observed.fetch(:actual) == observed.fetch(:expected)
      else raise "unsupported renderer comparison #{comparison.inspect}"
      end
    end

    # What canon's be_xml_equivalent_to matcher decides, with its default profile.
    def xml_equivalent?(observed, expected)
      require "canon"
      require "canon/comparison"
      require "canon/config"
      result = Canon::Comparison.equivalent?(expected, observed)
      return result.equivalent? if result.is_a?(Canon::Comparison::ComparisonResult)
      return result[:differences].empty? if result.is_a?(Hash)

      result
    end
  end
end

# The profiles a consumer reads, as this checkout's specs select them: never
# every file under contracts/facade, since two versions of one profile
# supersede the same rows and only one is ever selected. A new version of a
# selected profile measures against the frozen rows it will replace, never
# against the previous version: a consumer selects one version, never both.
require File.join(candidate, "spec/support/shared_facade_successors")
family = ->(name) { name.sub(/-v[0-9]+\z/, "") }
existing = SharedFacadeSuccessors::PROFILES.reject { |name| family.call(name) == family.call(profile) }.map do |name|
  FacadeSuccessors.load(root, name)
end
superseded = existing.flat_map do |data|
  data.fetch("cases").map { |entry| entry.fetch("source").values_at("path", "id") }
end
# A successor supersedes a frozen row, never another profile's successor: its
# source records the frozen ID, and a consumer applies every selected profile
# to the frozen payload. A row whose successor expectation changed again needs
# a new version of the profile that holds it.
successor_ids = existing.flat_map { |data| data.fetch("cases").map { |entry| entry.fetch("id") } }
owner_of = lambda do |id|
  data = existing.find { |profile| profile.fetch("cases").any? { |entry| entry.fetch("id") == id } }
  data&.fetch("profile")
end
applied = lambda do |path, rows|
  existing.reduce(rows) { |acc, data| FacadeSuccessors.select(data, path, acc) }
end
claim = lambda do |path, id|
  abort "#{path}##{id} is already superseded by another profile" if superseded.include?([path, id])
  { "id" => "#{id}-#{profile}",
    "source" => { "path" => path, "id" => id,
                  "sha256" => Digest::SHA256.file(File.join(root, path)).hexdigest } }
end
cases = []

# --- corpus rows -----------------------------------------------------------

Dir.glob(File.join(root, "corpus/*/*.yaml")).each do |path|
  relative = "corpus/#{path.delete_prefix("#{root}/corpus/")}"
  data = YAML.safe_load_file(path, aliases: false)
  next if data.fetch("schema") == "plurimath-corpus/rejections/1"

  applied.call(relative, data.fetch("cases")).each do |row|
    formula = Plurimath::Math.parse(row.fetch("input").dup, row.fetch("input_format").to_sym)
    options = row["call"] ? Sweep::CallOptions.build(row["call"]) : {}
    # Match the recorded sequence: one formula reused across every target.
    changes = {}
    data.fetch("targets").each do |target|
      previous = row.fetch("expected")[target]
      next if previous.nil?

      begin
        measured = options.empty? ? formula.public_send("to_#{target}") : formula.public_send("to_#{target}", **options)
        expected = previous.is_a?(String) ? measured : { "output" => measured }
      rescue Plurimath::Math::ParseError => e
        expected = if previous.is_a?(Hash) && previous.key?("error")
                     previous
                   else
                     { "error" => { "category" => "parse_error", "error_class" => e.class.name, "message" => e.message } }
                   end
      end
      changes[target] = expected unless expected == previous
    end
    # The model is recorded after rendering, as the generator records it; a
    # reader change moves it with the expectations it explains.
    model = CorpusGenerator.serialize_node(formula, row.fetch("id"))
    next if changes.empty? && model == row.fetch("model")

    if successor_ids.include?(row.fetch("id"))
      abort "#{relative}##{row.fetch('id')} is already superseded by #{owner_of.call(row.fetch('id'))}: " \
            "publish a new version of that profile instead of chaining this one"
    end
    in_schema = SUPERSEDABLE_FORMATS.include?(relative.split("/")[1]) && (changes.keys - SUPERSEDABLE_TARGETS).empty?
    expressible = in_schema && !row.key?("call")
    abort "#{relative}##{row.fetch('id')} changes #{changes.keys.inspect}, which no successor may replace" unless expressible
    successor = claim.call(relative, row.fetch("id"))
    successor = successor.merge("model" => model) unless model == row.fetch("model")
    cases << (changes.empty? ? successor : successor.merge("expected" => changes))
  end
end
corpus_cases = cases.length

# --- renderer fixture rows ---------------------------------------------------

path = "fixtures/renderer-expectations.yaml"
# A row no spec names is replayed by nothing, so nothing verifies a successor
# for it; its drift is not this profile's to record.
replayed = Dir.glob(File.join(candidate, "spec/**/*.rb")).flat_map do |file|
  File.read(file).scan(/shared renderer fixture", "([^"]+)"/).flatten
end
unreplayed = []
checked = lambda do |row, line, observed, expected, comparison|
  return if Sweep::RendererCheck.satisfied?(observed, expected, comparison)

  unless STRING_COMPARISONS.include?(comparison) && expected.is_a?(String)
    abort "#{path}##{row.fetch('id')} assertion #{line} is not a string equality a successor may replace"
  end
  { "assertion_line" => line, "expected" => observed }
end
applied.call(path, YAML.safe_load_file(File.join(root, path), aliases: false).fetch("cases")).each do |row|
  replacements = []
  if row.key?("program")
    checks = row.fetch("program").fetch("steps").select { |step| CHECK_STEPS.include?(step["kind"]) }
    index = 0
    SharedRendererFixtures.run_program(row, context: Sweep::DecodeContext.new) do |actual, expected, comparison|
      step = checks.fetch(index)
      index += 1
      next if step["kind"] == "assert_refusal"

      replacement = checked.call(row, step.fetch("assertion_line"), actual, expected, comparison)
      replacements << replacement if replacement
    end
  else
    actual = SharedRendererFixtures.render(row)
    observations = row["observations"] || [{ "comparison" => row.fetch("comparison"), "expected" => row.fetch("expected") }]
    observations.each do |observation|
      observed = observation["observation"] ? SharedRendererFixtures.observe(actual, observation.fetch("observation")) : actual
      line = observation.fetch("assertion_line") { row.fetch("source").fetch("assertion_line") }
      replacement = checked.call(row, line, observed, observation.fetch("expected"), observation.fetch("comparison"))
      replacements << replacement if replacement
    end
  end
  next if replacements.empty?

  if successor_ids.include?(row.fetch("id"))
    abort "#{path}##{row.fetch('id')} is already superseded by #{owner_of.call(row.fetch('id'))}: " \
          "publish a new version of that profile instead of chaining this one"
  end
  unless replayed.include?(row.fetch("id"))
    unreplayed << row.fetch("id")
    next
  end
  abort "#{path}##{row.fetch('id')} changes an observation, which no successor may replace" if row.key?("observations")
  cases << claim.call(path, row.fetch("id")).merge("renderer_assertions" => replacements)
end
warn "changed but replayed by no spec, so not superseded: #{unreplayed.join(', ')}" unless unreplayed.empty?
renderer_cases = cases.length

# --- parser fixture render observations --------------------------------------

# A parser fixture's render_equal observation is a writer's answer for the model
# a parser built, recorded as text. A writer change moves it; the parse, the
# model observation and the other steps are not this profile's to touch.
PARSER_FIXTURES = %w[fixtures/parser-expectations.yaml fixtures/xml-parser-expectations.yaml].freeze
PARSER_RENDER_METHODS = %w[to_asciimath to_latex to_mathml to_omml to_html to_unicodemath].freeze
PARSER_FIXTURES.each do |path|
  applied.call(path, YAML.safe_load_file(File.join(root, path), aliases: false).fetch("cases")).each do |row|
    row.fetch("configuration").each_key do |key|
      abort "#{path}##{row.fetch('id')}: a configured parser is not measured" unless key == "locale"
    end
    parser = Object.const_get("Plurimath::#{row.fetch('parser_class')}")
    row.fetch("sequence", []).each do |step|
      input = step.fetch("input").dup
      input = input.gsub(/\s/, "") if step.fetch("input_transform") == "strip_whitespace"
      locale = row.fetch("configuration")["locale"]
      parsed = nil
      parse = lambda do
        parsed ||= if locale
                     Plurimath.with_configuration do |config|
                       config.locale = locale
                       parser.new(input).parse
                     end
                   else
                     parser.new(input).parse
                   end
      end
      changed = false
      step.fetch("observations", []).each do |observation|
        case observation["kind"]
        when "render_equal"
          method = observation.fetch("method")
          abort "#{path}##{row.fetch('id')}: unsupported render observation" unless PARSER_RENDER_METHODS.include?(method)
          recipe = observation.fetch("expected")
          abort "#{path}##{row.fetch('id')}: render observation expected is not a literal" unless recipe.is_a?(Hash) && recipe["kind"] == "literal"

          measured = parse.call.public_send(method)
          next if measured == recipe.fetch("value")

          if successor_ids.include?(row.fetch("id"))
            abort "#{path}##{row.fetch('id')} is already superseded by #{owner_of.call(row.fetch('id'))}: " \
                  "publish a new version of that profile instead of chaining this one"
          end
          abort "#{path}##{row.fetch('id')} changes both its model and render observations" if changed
          cases << claim.call(path, row.fetch("id")).merge(
            "render_observation" => { "parse_id" => step.fetch("parse_id"), "method" => method, "expected" => measured },
          )
          changed = true
        when "model_equal"
          expected = SharedModelRecipes.build(observation.fetch("expected"), {})
          measured = parse.call
          next if measured == expected

          if successor_ids.include?(row.fetch("id"))
            abort "#{path}##{row.fetch('id')} is already superseded by #{owner_of.call(row.fetch('id'))}: " \
                  "publish a new version of that profile instead of chaining this one"
          end
          abort "#{path}##{row.fetch('id')} changes both its model and render observations" if changed
          cases << claim.call(path, row.fetch("id")).merge(
            "model_observation" => { "parse_id" => step.fetch("parse_id"),
                                     "expected" => Sweep::ModelRecipe.build(measured) },
          )
          changed = true
        end
      end
    end
  end
end

abort "the candidate changes no frozen expectation; there is nothing to succeed" if cases.empty?
lockfile = "#{ENV.fetch('BUNDLE_GEMFILE', File.join(candidate, 'Gemfile'))}.lock"
data = { "schema" => "plurimath-facade/successors/1", "profile" => profile,
         "producer" => { "repository" => "https://github.com/plurimath/plurimath",
                         "commit" => git.call("rev-parse", "HEAD"), "ruby" => RUBY_DESCRIPTION,
                         "lockfile_sha256" => Digest::SHA256.file(lockfile).hexdigest,
                         "generator_sha256" => Digest::SHA256.file(__FILE__).hexdigest,
                         "dependencies" => Gem.loaded_specs.sort.to_h.transform_values { |spec| spec.version.to_s } },
         "cases" => cases }
File.write(destination, "#{JSON.pretty_generate(data)}\n")
puts "#{cases.length} successors (#{corpus_cases} corpus, #{renderer_cases - corpus_cases} renderer, " \
     "#{cases.length - renderer_cases} parser observation) " \
     "measured from #{data.fetch('producer').fetch('commit')}"
