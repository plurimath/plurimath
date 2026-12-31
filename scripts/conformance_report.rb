# frozen_string_literal: true

# Generates the public conformance and provenance report
# (docs/conformance-report.adoc) from this repository, the pinned
# plurimath-testsuite commit and the engine manifest snapshot
# (scripts/conformance_engines.json).
#
# Usage:
#   bundle exec ruby scripts/conformance_report.rb [--output FILE] [--check]
#     [--testsuite DIR] [--engines FILE] [--evidence FILE]
#     [--no-cross-process]
#
#   bundle exec ruby scripts/conformance_report.rb --refresh-engines
#     [--engines-root DIR] [--engines FILE]
#
# --output FILE       write the report to FILE (default
#                     docs/conformance-report.adoc).
# --check             do not write; exit 1 when the committed report differs.
# --testsuite DIR     plurimath-testsuite git repository that contains the
#                     commit recorded for submodules/plurimath-testsuite in
#                     this checkout's HEAD (default: the submodule itself).
#                     Only that commit is read, through git, so the working
#                     tree of DIR does not matter.
# --engines FILE      engine manifest snapshot (default
#                     scripts/conformance_engines.json).
# --evidence FILE     also write the JSON evidence (counts, digests, checks).
# --no-cross-process  skip the second-process determinism comparison.
#
# --refresh-engines   read the sibling engine checkouts under --engines-root
#                     (default: the parent of this repository) and rewrite the
#                     engine manifest snapshot from their manifests at
#                     origin/main, falling back to the working tree. The
#                     snapshot records each repository's commit so every
#                     engine figure cites its source.
#
# What the report derives:
#
# * Notations and writers: Plurimath::Math::VALID_TYPES and the Formula
#   writer list.
# * The shared corpus: groups, cases and rejection cases per notation from
#   the pinned testsuite's corpus/ payloads, and the corpus provenance.
# * Stage generations: the testsuite's append-only generation ledgers, the
#   roundtrip pin, and the latest-revision roundtrip cases and outcomes.
# * The reference catalog: Plurimath::Catalog.entries (symbols, functions,
#   arities, format availability) and the symbol index counts.
# * Byte determinism: every WARM_SAMPLES input is parsed twice and written
#   twice by every Formula writer in one process, and the combined digest is
#   compared with a second process.
# * Safe-parsing limits: the live Ruby constants and the reviewed limits
#   recorded in the engine snapshot.
# * Engines and release matrix: the manifest snapshot plus this repository's
#   gemspec and release workflow.
#
# The report text is deterministic: no timestamps, no machine figures and
# no source commit of this repository. The JSON evidence file additionally
# records the byte-determinism digests.
#
# Exit status: 0 on success; 1 with --check when the report file differs
# from the generated text or when a determinism check fails; 2 on a usage,
# testsuite or baseline error.

require "digest"
require "json"
require "open3"
require "optparse"
require "rbconfig"
require "yaml"

module ConformanceReport
  ROOT = File.expand_path("..", __dir__)
  LIB = File.join(ROOT, "lib")
  SUBMODULE = "submodules/plurimath-testsuite"
  DEFAULT_OUTPUT = File.join(ROOT, "docs", "conformance-report.adoc")
  DEFAULT_TESTSUITE = File.join(ROOT, SUBMODULE)
  DEFAULT_ENGINES = File.join(ROOT, "scripts", "conformance_engines.json")
  ENGINES_SCHEMA = "plurimath-conformance/engines/1"
  EVIDENCE_SCHEMA = "plurimath-conformance/report/1"
  ENGINE_REPOS = %w[plurimath-ts plurimath-rs plurimath-python amath-rs].freeze

  WRITERS = {
    "asciimath" => :to_asciimath,
    "content_mathml" => :to_content_mathml,
    "html" => :to_html,
    "latex" => :to_latex,
    "mathml" => :to_mathml,
    "omml" => :to_omml,
    "openmath" => :to_openmath,
    "unicodemath" => :to_unicodemath,
  }.freeze

  class UsageError < StandardError; end
  class MeasurementError < StandardError; end

  module_function

  def parse_options(argv)
    options = { output: DEFAULT_OUTPUT, check: false, testsuite: DEFAULT_TESTSUITE,
                engines: DEFAULT_ENGINES, evidence: nil, cross_process: true,
                refresh_engines: false, engines_root: File.expand_path("..", ROOT) }
    OptionParser.new do |opts|
      opts.on("--output FILE") { |v| options[:output] = v }
      opts.on("--check") { options[:check] = true }
      opts.on("--testsuite DIR") { |v| options[:testsuite] = v }
      opts.on("--engines FILE") { |v| options[:engines] = v }
      opts.on("--evidence FILE") { |v| options[:evidence] = v }
      opts.on("--no-cross-process") { options[:cross_process] = false }
      opts.on("--refresh-engines") { options[:refresh_engines] = true }
      opts.on("--engines-root DIR") { |v| options[:engines_root] = v }
    end.parse!(argv)
    options
  rescue OptionParser::ParseError => e
    raise UsageError, e.message
  end

  def call(argv)
    options = parse_options(argv)
    return refresh_engines(options) if options[:refresh_engines]

    require File.join(LIB, "plurimath")
    evidence = collect(options)
    text = render(evidence)
    File.write(options[:evidence], "#{JSON.pretty_generate(evidence)}\n") if options[:evidence]
    write_or_check(text, options, evidence.dig("determinism", "ok") ? true : false)
  rescue UsageError => e
    warn "conformance_report: #{e.message}"
    2
  rescue MeasurementError => e
    warn "conformance_report: #{e.message}"
    1
  end

  def write_or_check(text, options, determinism_ok)
    if options[:check]
      current = File.exist?(options[:output]) ? File.read(options[:output]) : ""
      report_difference(options[:output], current, text) unless current == text
      warn "conformance_report: byte determinism check failed" unless determinism_ok
      return current == text && determinism_ok ? 0 : 1
    end
    File.write(options[:output], text)
    warn "conformance_report: byte determinism check failed" unless determinism_ok
    determinism_ok ? 0 : 1
  end

  def report_difference(path, current, expected)
    current_lines = current.lines
    expected_lines = expected.lines
    index = (0...[current_lines.size, expected_lines.size].max).find do |i|
      current_lines[i] != expected_lines[i]
    end
    warn "conformance_report: #{path} differs at line #{index + 1}" if index
  end

  # ---- collection --------------------------------------------------------

  def collect(options)
    {
      "schema" => EVIDENCE_SCHEMA,
      "testsuite" => testsuite_info(options[:testsuite]),
      "notations" => notation_info,
      "catalog" => catalog_info,
      "determinism" => determinism_summary(cross_process: options[:cross_process]),
      "engines" => engines,
      "ruby" => ruby_info,
    }.tap do |evidence|
      evidence["limits"] = limit_info(evidence["engines"])
    end
  end

  def testsuite_info(repository)
    commit = submodule_commit
    verify_testsuite_commit(repository, commit)
    stages = stage_info(repository, commit)
    {
      "repository" => SUBMODULE,
      "commit" => commit,
      "corpus" => corpus_info(repository, commit),
      "stages" => stages,
      "pins" => pin_info(stages),
      "parity" => parity_info(repository, commit),
    }
  end

  def submodule_commit
    out, _err, status = Open3.capture3("git", "-C", ROOT, "rev-parse", "HEAD:#{SUBMODULE}")
    raise UsageError, "cannot read the #{SUBMODULE} commit from HEAD" unless status.success?

    out.strip
  end

  def verify_testsuite_commit(repository, commit)
    _out, _err, status = Open3.capture3("git", "-C", repository, "cat-file", "-e",
                                        "#{commit}^{commit}")
    unless status.success?
      raise UsageError, "#{repository} does not contain testsuite commit #{commit} " \
                        "(run git submodule update --init #{SUBMODULE})"
    end
  end

  def git_show(repository, commit, path)
    out, _err, status = Open3.capture3("git", "-C", repository, "show", "#{commit}:#{path}")
    raise UsageError, "cannot read #{path} at #{commit}" unless status.success?

    out
  end

  def git_ls(repository, commit, dir)
    out, _err, status = Open3.capture3("git", "-C", repository, "ls-tree", "-r",
                                       "--name-only", commit, "#{dir}/")
    raise UsageError, "cannot list #{dir} at #{commit}" unless status.success?

    out.lines.map(&:strip).reject(&:empty?).sort
  end

  def yaml_at(repository, commit, path)
    YAML.safe_load(git_show(repository, commit, path), aliases: false)
  end

  def corpus_info(repository, commit)
    files = git_ls(repository, commit, "corpus").select { |path| path.end_with?(".yaml") }
    raise UsageError, "no corpus payloads at #{commit}" if files.empty?

    rows = files.reject { |path| path == "corpus/provenance.yaml" }
      .group_by { |path| path.split("/")[1] }
      .map { |notation, paths| corpus_notation(repository, commit, notation, paths) }
      .sort_by { |row| row["notation"] }
    provenance = yaml_at(repository, commit, "corpus/provenance.yaml")
    {
      "notations" => rows,
      "totals" => {
        "notations" => rows.size,
        "groups" => rows.sum { |row| row["groups"] },
        "cases" => rows.sum { |row| row["cases"] },
        "rejections" => rows.sum { |row| row["rejections"] },
      },
      "provenance" => {
        "schema" => provenance["schema"],
        "oracle_gem" => provenance.dig("oracle", "gem"),
        "oracle_version" => provenance.dig("oracle", "version"),
        "oracle_commit" => provenance.dig("oracle", "commit"),
        "payloads" => Array(provenance["payloads"]).size,
      },
    }
  end

  def corpus_notation(repository, commit, notation, paths)
    groups = 0
    cases = 0
    rejections = 0
    paths.each do |path|
      doc = yaml_at(repository, commit, path)
      count = Array(doc["cases"]).size
      groups += 1
      cases += count
      rejections += count if doc["schema"].to_s == "plurimath-corpus/rejections/1"
    end
    { "notation" => notation, "groups" => groups, "cases" => cases,
      "rejections" => rejections, "rendering" => cases - rejections }
  end

  def stage_info(repository, commit)
    ledgers = git_ls(repository, commit, "generations").select { |path| path.end_with?(".yaml") }
    ledgers.map { |path| stage_ledger(repository, commit, path) }
      .sort_by { |ledger| ledger["language"] }
      .map do |ledger|
        next ledger unless ledger["language"] == "roundtrip"

        ledger.merge("latest_cases" => roundtrip_cases(repository, commit, ledger))
      end
  end

  def stage_ledger(repository, commit, path)
    doc = yaml_at(repository, commit, path)
    entries = Array(doc["entries"])
    latest = entries.last || {}
    {
      "language" => doc["language"],
      "ledger" => path,
      "generations" => entries.size,
      "path" => latest["path"],
      "generation" => latest["generation"],
      "payloads" => latest["payloads"],
      "rows" => latest["rows"],
      "change" => latest["change"],
      "producers" => Array(latest["producer_kinds"]).sort,
      "digest" => latest["snapshot_digest"],
      "history" => entries.map { |entry| entry.slice("generation", "payloads", "rows", "change") },
    }
  end

  def roundtrip_cases(repository, commit, ledger)
    payloads = git_ls(repository, commit, "#{ledger.fetch('path')}/payloads")
      .select { |path| path.end_with?(".yaml") }
    cases = payloads.flat_map { |path| Array(yaml_at(repository, commit, path)["cases"]) }
    latest = latest_revisions(cases)
    outcomes = Hash.new(0)
    targets = Hash.new(0)
    latest.each do |kase|
      (kase["expected"] || {}).each do |target, value|
        targets[target] += 1
        outcomes[roundtrip_outcome(value)] += 1
      end
    end
    { "rows" => cases.size, "cases" => latest.size,
      "outcomes" => outcomes.sort.to_h, "targets" => targets.sort.to_h }
  end

  def latest_revisions(cases)
    cases.group_by { |kase| kase.fetch("id").sub(/-r\d+\z/, "") }.values.map do |revisions|
      revisions.max_by { |kase| revision_number(kase.fetch("id")) }
    end
  end

  def revision_number(id)
    match = id.match(/-r(\d+)\z/)
    match ? match[1].to_i : 1
  end

  def roundtrip_outcome(value)
    return "refused" if value.is_a?(Hash) && value.key?("refusal")

    value.is_a?(Hash) && value["lossless"] ? "lossless" : "lossy"
  end

  def pin_info(stages)
    { "roundtrip" => "spec/fixtures/roundtrip-pin.yml",
      "html" => "spec/fixtures/html-pin.yml" }.to_h do |language, path|
      doc = YAML.safe_load_file(File.join(ROOT, path), aliases: false)
      ledger = stages.find { |entry| entry["language"] == language }
      if ledger && (ledger["generation"] != doc["generation"] || ledger["digest"] != doc["snapshot_digest"])
        raise UsageError, "#{path} does not match the testsuite #{language} ledger"
      end

      [language, { "path" => path, "generation" => doc["generation"],
                   "commit" => doc["commit"], "digest" => doc["snapshot_digest"],
                   "matches_ledger" => !ledger.nil? }]
    end
  end

  def parity_info(repository, commit)
    matrix_path = "docs/stage-replay-matrix.adoc"
    exists = git_ls(repository, commit, "docs").include?(matrix_path)
    matrix = exists ? git_show(repository, commit, matrix_path) : ""
    lines = matrix.lines.map(&:strip)
    {
      "stage_replay_matrix" => exists ? matrix_path : nil,
      "recorded" => matrix[/state was read from GitHub on\s+([0-9-]+)/, 1],
      "done" => lines.count { |line| line == "|done" },
      "pending" => lines.count { |line| line == "|pending" },
      "superseded" => lines.count { |line| line.start_with?("|superseded") },
      "engine_replays_workflow" =>
        git_ls(repository, commit, ".github/workflows").include?(".github/workflows/engine-replays.yml"),
      "engine_replays_readme" => git_ls(repository, commit, "engines").include?("engines/README.md"),
    }
  end

  def notation_info
    types = Plurimath::Math::VALID_TYPES.keys.map(&:to_s).sort
    input_only = Plurimath::Math::INPUT_ONLY_TYPES.map(&:to_s).sort
    missing = WRITERS.reject { |_name, method| Plurimath::Math::Formula.method_defined?(method) }
    raise MeasurementError, "Formula is missing writers: #{missing.keys.join(', ')}" unless missing.empty?

    { "input" => types, "input_only" => input_only, "writers" => WRITERS.keys.sort }
  end

  def catalog_info
    entries = Plurimath::Catalog.entries
    symbols, functions = entries.partition { |entry| entry.fetch("kind") == "symbol" }
    arities = functions.group_by { |entry| entry["arity"] }.transform_values(&:size).sort.to_h
    {
      "entries" => entries.size, "symbols" => symbols.size,
      "functions" => functions.size, "arities" => arities,
      "format_status" => catalog_format_status(entries),
      "symbol_index" => symbol_index_counts
    }
  end

  def symbol_index_counts
    {
      "symbols" => Plurimath::Math::SymbolIndex::SYMBOLS.size,
      "parens" => Plurimath::Math::SymbolIndex::PARENS.size,
      "nary" => Plurimath::Math::SymbolIndex::NARY.size,
      "files" => Plurimath::Math::SymbolIndex::FILES.size + Plurimath::Math::SymbolIndex::PAREN_FILES.size,
    }
  end

  def catalog_format_status(entries)
    %w[asciimath latexmath mathml omml].to_h do |format|
      statuses = Hash.new(0)
      entries.each { |entry| statuses[entry.dig("formats", format, "status")] += 1 }
      [format, statuses.sort.to_h]
    end
  end

  # ---- determinism -------------------------------------------------------

  def determinism_summary(cross_process: true)
    result = determinism_run
    result["cross_process"] = cross_process ? determinism_cross_process(result) : { "checked" => false }
    result["ok"] = result["differing"].zero? && result["refused_inputs"].empty? &&
      (!result["cross_process"]["checked"] || result["cross_process"]["identical"])
    result
  end

  # Every WARM_SAMPLES input is parsed twice and each Formula writer is
  # called twice on each parse; all four outputs must be identical bytes.
  def determinism_run
    digest = Digest::SHA256.new
    compared = 0
    identical = 0
    skipped = []
    differing = []
    refused = []
    Plurimath::Math::VALID_TYPES.keys.map(&:to_s).sort.each do |type|
      formulas, refusal = determinism_formulas(type)
      if refusal
        refused << [type, refusal]
        next
      end
      WRITERS.each do |writer, method|
        bytes, error = determinism_bytes(formulas, method)
        if error
          skipped << [type, writer, error]
          next
        end
        compared += 1
        if bytes.uniq.size == 1 && bytes.first.is_a?(String)
          identical += 1
          digest << "#{type}/#{writer}\0" << bytes.first << "\0"
        else
          differing << [type, writer]
        end
      end
    end
    {
      "inputs" => Plurimath::Math::VALID_TYPES.size, "writers" => WRITERS.size,
      "compared" => compared, "identical" => identical,
      "differing" => differing.size, "differing_pairs" => differing,
      "skipped" => skipped.size, "skipped_pairs" => skipped,
      "refused_inputs" => refused, "digest" => "sha256:#{digest.hexdigest}"
    }
  end

  def determinism_formulas(type)
    sample = Plurimath::Math::WARM_SAMPLES.fetch(type.to_sym)
    [[Plurimath::Math.parse(sample, type.to_sym), Plurimath::Math.parse(sample, type.to_sym)], nil]
  rescue Plurimath::Error, LoadError => e
    [nil, e.class.name]
  end

  def determinism_bytes(formulas, method)
    bytes = formulas.flat_map do |formula|
      [formula.public_send(method), formula.public_send(method)]
    end
    [bytes, nil]
  rescue Plurimath::Error => e
    [nil, e.class.name]
  end

  def determinism_cross_process(parent)
    out, err, status = Open3.capture3(RbConfig.ruby, "-I", LIB, "-e", DETERMINISM_CHILD,
                                      chdir: ROOT)
    unless status.success?
      return { "checked" => true, "identical" => false, "error" => err.strip }
    end

    child = JSON.parse(out.lines.last.to_s)
    identical = child["digest"] == parent["digest"] &&
      child["compared"] == parent["compared"] && child["differing"].zero?
    { "checked" => true, "identical" => identical, "child_digest" => child["digest"] }
  rescue SystemCallError, JSON::ParserError => e
    { "checked" => true, "identical" => false, "error" => e.message }
  end

  DETERMINISM_CHILD = <<~RUBY
    require "json"
    require File.join(Dir.pwd, "scripts", "conformance_report")
    puts JSON.generate(ConformanceReport.determinism_child_result)
  RUBY

  def determinism_child_result
    require File.join(LIB, "plurimath")
    determinism_run.slice("compared", "differing", "digest")
  end

  # ---- limits, engines and Ruby metadata ---------------------------------

  def limit_info(engines)
    require File.join(LIB, "plurimath", "evaluation_request")
    request_source = File.read(File.join(ROOT, "lib/plurimath/evaluation_request.rb"))
    html_source = File.read(File.join(ROOT, "lib/plurimath/html/parser.rb"))
    quantity = Plurimath::EvaluationRequest::Quantity
    {
      "ruby" => {
        "evaluation_max_iterations" => Plurimath::Configuration::DEFAULT_MAX_ITERATIONS,
        "evaluation_request_ast_depth" => request_source[/depth > (\d+)/, 1].to_i,
        "quantity_max_bindings" => quantity::MAX_BINDINGS,
        "quantity_max_unit_bytes" => quantity::MAX_UNIT_BYTES,
        "html_json_nesting" => html_source[/depth >= (\d+)/, 1].to_i,
      },
      "stage_gems" => %w[amath latexmath umath].to_h do |gem_name|
        spec = Gem.loaded_specs[gem_name]
        [gem_name, { "version" => spec && spec.version.to_s,
                     "thread_native_depth" => stage_thread_depth(gem_name) }]
      end,
      "rust" => engines.dig("safety", "plurimath-rs") || {},
      "amath_rs" => engines.dig("safety", "amath-rs") || {},
    }
  end

  def stage_thread_depth(gem_name)
    config = case gem_name
             when "amath" then Amath::Configuration
             when "umath" then Umath::Configuration
             when "latexmath" then Latexmath::Configuration
             end
    config&.const_get(:THREAD_NATIVE_DEPTH)
  rescue NameError, LoadError
    nil
  end

  def ruby_info
    gemspec = File.read(File.join(ROOT, "plurimath.gemspec"))
    version = File.read(File.join(ROOT, "lib", "plurimath", "version.rb"))[/VERSION\s*=\s*"([^"]+)"/, 1]
    release = File.read(File.join(ROOT, ".github", "workflows", "release.yml"))
    {
      "package" => gemspec[/spec\.name\s*=\s*"([^"]+)"/, 1],
      "version" => version,
      "required_ruby" => gemspec[/required_ruby_version\s*=\s*Gem::Requirement\.new\("([^"]+)"\)/, 1],
      "license" => gemspec[/spec\.license\s*=\s*"([^"]+)"/, 1],
      "dependencies" => gemspec.scan(/add_dependency\s+"([^"]+)"/).flatten.sort,
      "release_workflow" => ".github/workflows/release.yml",
      "release_via_metanorma_ci" =>
        release.include?("metanorma/ci/.github/workflows/rubygems-release.yml"),
    }
  end

  def engines
    load_engines(DEFAULT_ENGINES)
  end

  def load_engines(path)
    data = JSON.parse(File.read(path))
    raise UsageError, "#{path}: not a #{ENGINES_SCHEMA} snapshot" unless data["schema"] == ENGINES_SCHEMA

    data
  rescue SystemCallError, JSON::ParserError => e
    raise UsageError, "cannot read engine snapshot #{path}: #{e.message}"
  end

  # ---- refresh-engines ---------------------------------------------------

  def refresh_engines(options)
    snapshot = build_engines(options[:engines_root])
    File.write(options[:engines], "#{JSON.pretty_generate(snapshot)}\n")
    $stdout.write("#{JSON.pretty_generate(snapshot)}\n")
    0
  rescue UsageError => e
    warn "conformance_report: #{e.message}"
    2
  end

  def build_engines(root)
    missing = ENGINE_REPOS.reject { |name| File.directory?(File.join(root, name)) }
    unless missing.empty?
      raise UsageError, "engine checkout(s) not found under #{root}: #{missing.join(', ')}"
    end

    @source_refs = {}
    {
      "schema" => ENGINES_SCHEMA,
      "sources" => ENGINE_REPOS.to_h { |name| [name, source_ref(root, name)] },
      "engines" => {
        "typescript" => typescript_engine(root),
        "rust" => rust_engine(root),
        "python" => python_engine(root),
        "wasm" => wasm_engine(root),
      },
      "safety" => {
        "plurimath-rs" => safety_probe(root, "plurimath-rs", "plurimath/"),
        "amath-rs" => safety_probe(root, "amath-rs", ""),
      },
    }
  end

  def source_ref(root, name)
    @source_refs ||= {}
    @source_refs[[root, name]] ||= begin
      dir = File.join(root, name)
      ref = git(dir, "rev-parse", "--verify", "origin/main") ? "origin/main" : "HEAD"
      { "ref" => ref, "commit" => git(dir, "rev-parse", ref) }
    end
  end

  def repo_file(root, name, path)
    dir = File.join(root, name)
    ref = source_ref(root, name)["ref"]
    out, _err, status = Open3.capture3("git", "-C", dir, "show", "#{ref}:#{path}")
    return out if status.success?

    file = File.join(dir, path)
    File.exist?(file) ? File.read(file) : nil
  rescue SystemCallError
    nil
  end

  def git(dir, *args)
    out, _err, status = Open3.capture3("git", "-C", dir, *args)
    status.success? ? out.strip : nil
  rescue SystemCallError
    nil
  end

  def typescript_engine(root)
    pkg = JSON.parse(repo_file(root, "plurimath-ts", "package.json"))
    alias_pkg = parse_optional_json(root, "plurimath-ts", "npm/plurimath-alias/package.json")
    publish = repo_file(root, "plurimath-ts", ".github/workflows/publish.yml").to_s
    {
      "package" => pkg["name"], "version" => pkg["version"], "registry" => "npm",
      "manifest" => "plurimath-ts/package.json",
      "requirements" => pkg.dig("engines", "node") ? "node #{pkg.dig('engines', 'node')}" : nil,
      "repository" => pkg.dig("repository", "url") || "https://github.com/plurimath/plurimath-ts",
      "release_workflow" => ".github/workflows/publish.yml",
      "trusted_publishing" => publish.include?("npm publish") && publish.include?("--provenance"),
      "wasm_parity_docs" => repo_file(root, "plurimath-ts", "docs/wasm-text-parsing.md") ? "docs/wasm-text-parsing.md" : nil,
      "alias" => alias_pkg && {
        "package" => alias_pkg["name"], "version" => alias_pkg["version"],
        "manifest" => "plurimath-ts/npm/plurimath-alias/package.json",
        "owner_registration_required" => publish.include?("trusted publisher registered")
      }
    }
  end

  def parse_optional_json(root, name, path)
    text = repo_file(root, name, path)
    text && JSON.parse(text)
  rescue JSON::ParserError
    nil
  end

  def rust_engine(root)
    cargo = repo_file(root, "plurimath-rs", "plurimath/Cargo.toml").to_s
    release = repo_file(root, "plurimath-rs", ".github/workflows/release.yml").to_s
    binary = repo_file(root, "plurimath-rs", ".github/workflows/release-binary.yml").to_s
    package = ini_section(cargo, "package")
    {
      "package" => ini_field(package, "name"), "version" => ini_field(package, "version"),
      "registry" => "crates.io", "manifest" => "plurimath-rs/plurimath/Cargo.toml",
      "requirements" => ini_field(package, "edition") ? "edition #{ini_field(package, 'edition')}" : nil,
      "repository" => ini_field(package, "repository") || "https://github.com/plurimath/plurimath-rs",
      "release_workflow" => ".github/workflows/release.yml",
      "trusted_publishing" => release.include?("crates-io-auth-action"),
      "binary_workflow" => ".github/workflows/release-binary.yml",
      "binary_targets" => binary.scan(/^\s*target:\s*([\w-]+)\s*$/).flatten.uniq.sort
    }
  end

  def ini_section(text, name)
    text[/^\[#{Regexp.escape(name)}\]\s*$(.*?)(?=^\[|\z)/m, 1] || ""
  end

  def ini_field(section, name)
    section[/^#{Regexp.escape(name)}\s*=\s*"([^"]+)"/, 1]
  end

  def python_engine(root)
    pyproject = repo_file(root, "plurimath-python", "pyproject.toml").to_s
    project = ini_section(pyproject, "project")
    wheels = repo_file(root, "plurimath-python", ".github/workflows/wheels.yml").to_s
    publish = repo_file(root, "plurimath-python", ".github/workflows/publish.yml").to_s
    {
      "package" => ini_field(project, "name"), "version" => ini_field(project, "version"),
      "registry" => "PyPI", "manifest" => "plurimath-python/pyproject.toml",
      "requirements" => "python #{ini_field(project, 'requires-python')}",
      "repository" => "https://github.com/plurimath/plurimath-python",
      "wheels_workflow" => ".github/workflows/wheels.yml",
      "wheel_targets" => wheels.scan(/dist:\s*([\w-]+)/).flatten.uniq.sort,
      "publish_workflow" => ".github/workflows/publish.yml",
      "pending_publisher_required" => publish.include?("pending-publisher"),
      "manual_dispatch_only" => publish.include?("workflow_dispatch") && !publish.match?(/^\s+push:/)
    }
  end

  def wasm_engine(root)
    manifest = parse_optional_json(root, "plurimath-ts", "assets/facade/manifest.json")
    wasm_workflow = repo_file(root, "plurimath-rs", ".github/workflows/wasm.yml").to_s
    asset = manifest && {
      "file" => manifest["file"], "bytes" => manifest["bytes"],
      "sha256" => manifest["sha256"], "abi" => manifest["abi"],
      "max_request_bytes" => manifest["max_request_bytes"],
      "source_revision" => manifest.dig("source", "revision"),
      "crate" => manifest.dig("source", "crate"),
      "wasm_target" => manifest.dig("source", "wasm_target"),
      "manifest" => "plurimath-ts/assets/facade/manifest.json"
    }
    {
      "package" => "plurimath-facade-wasm-runtime", "version" => nil,
      "registry" => "none (CI artifact)", "manifest" => asset && asset["manifest"],
      "repository" => "https://github.com/plurimath/plurimath-rs",
      "workflow" => ".github/workflows/wasm.yml", "published" => false,
      "artifact" => wasm_workflow.include?("plurimath-facade-wasm-runtime") ? "plurimath-facade-wasm-runtime" : nil,
      "runtime_docs" => repo_file(root, "plurimath-rs", "docs/wasm-runtime.md") ? "docs/wasm-runtime.md" : nil,
      "vendored_asset" => asset
    }
  end

  def safety_probe(root, name, prefix)
    dir = File.join(root, name)
    ref = source_ref(root, name)["ref"]
    probe = {
      "commit" => source_ref(root, name)["commit"],
      "proptest_paths" => git_grep(dir, ref, "proptest", "*.rs", "*.toml"),
      "catch_unwind_paths" => git_grep(dir, ref, "catch_unwind", "*.rs"),
      "resource_limit_paths" => git_grep(dir, ref, "resource_limit", "*.rs"),
      "native_depth_script" => git(dir, "cat-file", "-e", "#{ref}:.github/scripts/check-native-depth.py") ? ".github/scripts/check-native-depth.py" : nil,
    }
    probe.merge!(rust_limits(root, name, prefix))
    probe.merge!("native_depth_probe_depths" => native_depth_depths(root, name))
  end

  def git_grep(dir, ref, pattern, *pathspecs)
    out, _err, status = Open3.capture3("git", "-C", dir, "grep", "-l", pattern, ref, "--", *pathspecs)
    return [] unless status.success?

    out.lines.map { |line| line.strip.delete_prefix("#{ref}:") }.sort
  rescue SystemCallError
    []
  end

  def rust_limits(root, name, prefix)
    text_parse = repo_file(root, name, "#{prefix}src/text_parse.rs")
    json = repo_file(root, name, "#{prefix}src/json.rs")
    limits = {}
    limits["text_parse_depth_limit"] = text_parse[/depth > (\d+)/, 1].to_i if text_parse&.match?(/depth > (\d+)/)
    limits.merge!(json_limits(json)) if json
    limits
  end

  def json_limits(json)
    limits = {}
    if (depth = json[/MAX_JSON_DEPTH:\s*usize\s*=\s*([0-9_]+)/, 1])
      limits["json_max_depth"] = depth.delete("_").to_i
    end
    if (nodes = json[/MAX_JSON_NODES:\s*usize\s*=\s*([0-9_]+)/, 1])
      limits["json_max_nodes"] = nodes.delete("_").to_i
    end
    limits
  end

  def native_depth_depths(root, name)
    script = repo_file(root, name, ".github/scripts/check-native-depth.py").to_s
    match = script[/for depth in \[([0-9,\s]+)\]/, 1]
    match ? match.split(",").map { |value| value.strip.to_i }.sort : nil
  end

  # ---- rendering ---------------------------------------------------------

  def render(evidence)
    lines = []
    render_intro(lines, evidence)
    render_notations(lines, evidence)
    render_corpus(lines, evidence)
    render_stages(lines, evidence)
    render_catalog(lines, evidence)
    render_determinism(lines, evidence)
    render_limits(lines, evidence)
    render_parity(lines, evidence)
    render_release_matrix(lines, evidence)
    render_gaps(lines, evidence)
    render_reproducing(lines)
    lines.join("\n") << "\n"
  end

  def render_intro(lines, evidence)
    lines << "= Conformance and provenance report"
    lines << ""
    lines << "// Generated by scripts/conformance_report.rb. Do not edit."
    lines << "// Regenerate with: bundle exec ruby scripts/conformance_report.rb"
    lines << ""
    lines << "This report records the conformance, safety, catalog and distribution"
    lines << "facts of plurimath #{evidence.dig('ruby', 'version')} and its pinned shared"
    lines << "testsuite. Every figure names its source: figures in the sections that derive"
    lines << "from this repository or its pinned testsuite commit are *proven here*; figures"
    lines << "in the parity and engine sections are *referenced* from the file or engine"
    lines << "manifest that records them and are not re-executed by this generator."
    lines << ""
    lines << "Pinned testsuite: `#{evidence.dig('testsuite', 'repository')}` at commit"
    lines << "`#{evidence.dig('testsuite', 'commit')}` (the gitlink recorded by this"
    lines << "repository)."
    lines << ""
  end

  def render_notations(lines, evidence)
    notations = evidence.fetch("notations")
    inputs = notations["input"].map { |type| "`#{type}`" }.join(", ")
    input_only = notations["input_only"].empty? ? "none" : notations["input_only"].map { |type| "`#{type}`" }.join(", ")
    writers = notations["writers"].map { |writer| "`#{writer}`" }.join(", ")
    lines << "== Notations and formats"
    lines << ""
    lines << "*Input notations (#{notations['input'].size}):* #{inputs}."
    lines << ""
    lines << "*Input-only notations (no writer):* #{input_only}."
    lines << ""
    lines << "*Output writers (#{notations['writers'].size}):* #{writers}."
    lines << ""
    lines << "The input list is `Plurimath::Math::VALID_TYPES`; the writer list is the"
    lines << "`Formula` writer methods in `lib/plurimath/math/formula.rb`."
    lines << ""
  end

  def render_corpus(lines, evidence)
    corpus = evidence.dig("testsuite", "corpus")
    lines << "== Shared conformance corpus"
    lines << ""
    lines << "Counts are the payloads under `corpus/` in the pinned testsuite commit."
    lines << "A rejection payload holds inputs the gem refuses; the other payloads hold"
    lines << "rendering cases with an expectation for every listed target."
    lines << ""
    rows = [["Notation", "Groups", "Cases", "Rendering", "Rejection"]]
    corpus["notations"].each do |row|
      rows << [row["notation"], row["groups"], row["cases"], row["rendering"], row["rejections"]]
    end
    totals = corpus["totals"]
    rows << ["*Total*", "*#{totals['groups']}*", "*#{totals['cases']}*",
             "*#{totals['cases'] - totals['rejections']}*", "*#{totals['rejections']}*"]
    lines << table("1,1,1,1,1", rows)
    provenance = corpus["provenance"]
    lines << ""
    lines << "Corpus provenance (`corpus/provenance.yaml`, schema `#{provenance['schema']}`):"
    lines << "oracle `#{provenance['oracle_gem']}` #{provenance['oracle_version']} at"
    lines << "`#{provenance['oracle_commit']}`, #{provenance['payloads']} payloads recorded."
    lines << ""
  end

  def render_stages(lines, evidence)
    stages = evidence.dig("testsuite", "stages")
    lines << "== Stage corpora and generations"
    lines << ""
    lines << "Each stage language has an append-only generation ledger under"
    lines << "`generations/` in the pinned testsuite. The table shows the latest"
    lines << "generation recorded for each language."
    lines << ""
    rows = [["Language", "Generations", "Latest", "Payloads", "Rows", "Change", "Producers"]]
    stages.each do |stage|
      rows << [stage["language"], stage["generations"], stage["generation"],
               stage["payloads"], stage["rows"], stage["change"],
               stage["producers"].join(", ")]
    end
    lines << table("1,1,1,1,1,1,2", rows)
    render_roundtrip(lines, stages.find { |stage| stage["language"] == "roundtrip" })
    render_pins(lines, evidence.dig("testsuite", "pins"))
  end

  def render_roundtrip(lines, roundtrip)
    return unless roundtrip

    latest = roundtrip["latest_cases"]
    lines << ""
    lines << "The roundtrip ledger records #{roundtrip['generations']} generations; every"
    lines << "generation keeps the earlier rows byte for byte and adds superseding `-rN`"
    lines << "rows. Generation #{roundtrip['generation']} has #{latest['rows']} rows; the"
    lines << "latest revision per case is #{latest['cases']} cases."
    lines << ""
    rows = [["Generation", "Payloads", "Rows", "Change"]]
    roundtrip["history"].each do |entry|
      rows << [entry["generation"], entry["payloads"], entry["rows"], entry["change"]]
    end
    lines << table("1,1,1,1", rows)
    lines << ""
    outcomes = latest["outcomes"]
    lines << "Latest roundtrip revision outcomes across targets: " \
             "#{outcomes.fetch('lossless', 0)} lossless, #{outcomes.fetch('lossy', 0)} lossy, " \
             "#{outcomes.fetch('refused', 0)} refused."
    lines << ""
  end

  def render_pins(lines, pins)
    lines << ""
    lines << "Replay pins in `spec/fixtures/`:"
    lines << ""
    rows = [["Pin", "Language", "Generation", "Digest", "Matches ledger"]]
    pins.each do |language, pin|
      rows << [pin["path"], language, pin["generation"], "`#{pin['digest']}`",
               pin["matches_ledger"] ? "yes" : "no"]
    end
    lines << table("2,1,1,2,1", rows)
    lines << ""
  end

  def render_catalog(lines, evidence)
    catalog = evidence.fetch("catalog")
    index = catalog.fetch("symbol_index")
    lines << "== Reference catalog"
    lines << ""
    lines << "`Plurimath::Catalog.entries` is evaluated in this checkout; every entry"
    lines << "validates when the catalog is built."
    lines << ""
    rows = [["Catalog figure", "Value"],
            ["Catalog entries", catalog["entries"]],
            ["Symbol entries", catalog["symbols"]],
            ["Function entries", catalog["functions"]],
            ["Functions by arity", catalog["arities"].map { |name, count| "#{name} #{count}" }.join(", ")]]
    { "symbols" => "symbol classes", "parens" => "parenthesis classes", "nary" => "n-ary symbols",
      "files" => "symbol source files" }.each do |key, label|
      rows << ["Symbol index #{label}", index[key]]
    end
    lines << table("2,1", rows)
    lines << ""
    lines << "Catalog format availability (`formats` status per entry):"
    lines << ""
    rows = [["Format", "available", "limited", "unavailable"]]
    catalog["format_status"].each do |format, statuses|
      rows << [format, statuses.fetch("available", 0), statuses.fetch("limited", 0),
               statuses.fetch("unavailable", 0)]
    end
    lines << table("1,1,1,1", rows)
    lines << ""
  end

  def render_determinism(lines, evidence)
    determinism = evidence.fetch("determinism")
    cross = determinism.fetch("cross_process")
    lines << "== Byte determinism"
    lines << ""
    lines << "Every one of the #{determinism['inputs']} `Plurimath::Math::WARM_SAMPLES`"
    lines << "inputs is parsed twice into separate formulas, and each of the"
    lines << "#{determinism['writers']} writers is called twice on each formula. All four"
    lines << "outputs must be byte-identical."
    lines << ""
    rows = [["Determinism check", "Value"],
            ["Inputs", determinism["inputs"]],
            ["Writers", determinism["writers"]],
            ["Output comparisons", determinism["compared"]],
            ["Identical", determinism["identical"]],
            ["Differing", determinism["differing"]],
            ["Skipped (writer refuses the input)", determinism["skipped"]],
            ["Refused inputs", determinism["refused_inputs"].size],
            ["In-process result", determinism["ok"] ? "pass" : "FAIL"]]
    comparison = if cross["checked"]
                   cross["identical"] ? "identical" : "DIFFERENT"
                 else
                   "not run (--no-cross-process)"
                 end
    rows << ["Second-process comparison", comparison]
    lines << table("2,1", rows)
    lines << ""
    if determinism["skipped_pairs"].any?
      pairs = determinism["skipped_pairs"].map { |type, writer, error| "`#{type}`/`#{writer}` (#{error})" }.join(", ")
      lines << "Skipped writer/input pairs: #{pairs}."
      lines << ""
    end
    lines << "The combined output digest is recorded in the JSON evidence file"
    lines << "(`--evidence FILE`), not in this page, so the page stays identical across"
    lines << "platforms."
    lines << ""
  end

  def render_limits(lines, evidence)
    limits = evidence.fetch("limits")
    ruby = limits.fetch("ruby")
    lines << "== Safe parsing and resource limits"
    lines << ""
    lines << "Ruby limits (read from the loaded library):"
    lines << ""
    rows = [["Limit", "Value", "Source"],
            ["Evaluation iteration cap", ruby["evaluation_max_iterations"],
             "`lib/plurimath/configuration.rb`"],
            ["Evaluation request AST depth", ruby["evaluation_request_ast_depth"],
             "`lib/plurimath/evaluation_request.rb`"],
            ["Quantity bindings cap", ruby["quantity_max_bindings"],
             "`lib/plurimath/evaluation_request/quantity.rb`"],
            ["Quantity unit bytes cap", ruby["quantity_max_unit_bytes"],
             "`lib/plurimath/evaluation_request/quantity.rb`"],
            ["HTML JSON nesting refusal", ruby["html_json_nesting"],
             "`lib/plurimath/html/parser.rb`"]]
    lines << table("2,1,2", rows)
    lines << ""
    lines << "`Plurimath::Math.parse` raises `Plurimath::Math::ParseError` for every"
    lines << "refused input, including input whose nesting exhausts the Ruby stack; the"
    lines << "guard covers the parser and typed-model build, so a caller does not receive a"
    lines << "`SystemStackError`. `spec/plurimath/parse_limits_spec.rb` covers deep"
    lines << "AsciiMath and HTML nesting. The three stage gems"
    lines << "(#{stage_gem_sentence(limits['stage_gems'])})"
    lines << "report nesting refusals as their own `NestingTooDeep < ParseError` and cap"
    lines << "off-main-thread native parsing at their `THREAD_NATIVE_DEPTH`."
    lines << ""
    render_rust_limits(lines, limits.fetch("rust"), "plurimath-rs")
    render_rust_limits(lines, limits.fetch("amath_rs"), "amath-rs")
    lines << "The `plurimath-rs` property suite drives `plurimath::parse(input, \"asciimath\")`,"
    lines << "which runs through `amath::Parser`; that gives facade-level no-panic"
    lines << "evidence for the AsciiMath stage as consumed by `plurimath-rs`."
    lines << "`amath-rs` has no standalone property or fuzz suite at the recorded"
    lines << "commit (pending); its native depth probe and `catch_unwind` boundary"
    lines << "are the evidence listed above."
    lines << ""
  end

  def stage_gem_sentence(stage_gems)
    stage_gems.map do |name, details|
      version = details.is_a?(Hash) ? details["version"] : details
      depth = details.is_a?(Hash) ? details["thread_native_depth"] : nil
      text = "`#{name}` #{version}"
      text += " (THREAD_NATIVE_DEPTH #{depth})" if depth
      text
    end.join(", ")
  end

  def render_rust_limits(lines, probe, name)
    lines << "=== #{name}"
    lines << ""
    rows = [["Limit or evidence", "Value"],
            ["text_parse depth limit", probe["text_parse_depth_limit"]],
            ["JSON nesting limit", probe["json_max_depth"]],
            ["JSON node limit", probe["json_max_nodes"]],
            ["Native depth probe depths", Array(probe["native_depth_probe_depths"]).join(", ")],
            ["Native depth script", probe["native_depth_script"]],
            ["Property/no-panic test paths", Array(probe["proptest_paths"]).join(", ")],
            ["catch_unwind paths", Array(probe["catch_unwind_paths"]).join(", ")],
            ["resource_limit paths", Array(probe["resource_limit_paths"]).join(", ")]]
    rows.each { |row| row[1] = "none recorded" if row[1].nil? || row[1].to_s.empty? }
    lines << table("2,2", rows)
    lines << ""
    lines << "Recorded from the engine snapshot for `#{name}` at commit `#{probe['commit']}`."
    lines << ""
  end

  def render_parity(lines, evidence)
    parity = evidence.dig("testsuite", "parity")
    determinism = evidence.fetch("determinism")
    lines << "== Cross-engine parity evidence (referenced)"
    lines << ""
    lines << "These records are not re-executed by this generator. They are the"
    lines << "locations that hold the parity evidence; the states are as those files"
    lines << "record them."
    lines << ""
    rows = [["Evidence", "Location", "Coverage", "State"],
            ["Ruby shared corpus replay", "`spec/conformance/shared_corpus_spec.rb`",
             "Every pinned corpus payload in the Ruby suite",
             "exercised by the Ruby suite"],
            ["Ruby roundtrip replay", "`scripts/replay_stage_roundtrips.rb`, `spec/conformance/stage_roundtrips_spec.rb`",
             "Pinned roundtrip generation through `Plurimath::Math.parse` and the writers",
             "exercised by the Ruby suite"],
            ["Testsuite engine replays", "testsuite `.github/workflows/engine-replays.yml`, `engines/README.md`",
             "Raw-tree rows on parsanol WASM and Rust engines; mathml/omml model roundtrips on the Rust model crates",
             parity["engine_replays_workflow"] ? "recorded in the testsuite CI" : "not recorded"],
            ["Stage replay matrix", "testsuite `docs/stage-replay-matrix.adoc`",
             "Consumer, generation, boundary, runtime and OS matrix",
             "#{parity['done']} done, #{parity['pending']} pending, #{parity['superseded']} superseded (read #{parity['recorded'] || 'unknown'})"],
            ["Byte determinism", "this report",
             "#{determinism['compared']} output comparisons across #{determinism['inputs']} inputs and #{determinism['writers']} writers",
             determinism["ok"] ? "proven here (pass)" : "proven here (FAIL)"]]
    lines << table("1,2,2,2", rows)
    lines << ""
    lines << "The testsuite engine replays pin individual generations (latex generation 3,"
    lines << "asciimath generation 5, unicode generation 4 on parsanol WASM and Rust;"
    lines << "mathml generation 3 and omml generation 2 on the Rust model crates) rather"
    lines << "than the latest generation of each ledger; see that workflow for the exact"
    lines << "refs. The stage replay matrix is a dated snapshot and does not record"
    lines << "generations newer than its read date."
    lines << ""
  end

  def render_release_matrix(lines, evidence)
    ruby = evidence.fetch("ruby")
    engines = evidence.fetch("engines").fetch("engines")
    sources = evidence.fetch("engines").fetch("sources")
    lines << "== Engines and release matrix"
    lines << ""
    rows = [["Engine", "Package", "Registry", "Version", "Requirement", "Source"],
            ["Ruby", ruby["package"], "RubyGems", ruby["version"],
             "Ruby #{ruby['required_ruby']}", "`plurimath.gemspec`"],
            ["TypeScript", engines.dig("typescript", "package"), engines.dig("typescript", "registry"),
             engines.dig("typescript", "version"), engines.dig("typescript", "requirements"),
             "`plurimath-ts` at `#{sources.dig('plurimath-ts', 'commit')}`"],
            ["Rust", engines.dig("rust", "package"), engines.dig("rust", "registry"),
             engines.dig("rust", "version"), engines.dig("rust", "requirements"),
             "`plurimath-rs` at `#{sources.dig('plurimath-rs', 'commit')}`"],
            ["Python", engines.dig("python", "package"), engines.dig("python", "registry"),
             engines.dig("python", "version"), engines.dig("python", "requirements"),
             "`plurimath-python` at `#{sources.dig('plurimath-python', 'commit')}`"],
            ["WASM", engines.dig("wasm", "package"), engines.dig("wasm", "registry"),
             "n/a", "wasm32-unknown-unknown",
             "`plurimath-rs` at `#{sources.dig('plurimath-rs', 'commit')}`"]]
    lines << table("1,2,1,1,2,2", rows)
    lines << ""
    lines << "Version numbers are read from each repository's manifest at the recorded"
    lines << "commit. They are repository versions, not a live registry query."
    lines << ""
    render_release_channels(lines, ruby, engines)
  end

  def render_release_channels(lines, ruby, engines)
    typescript = engines.fetch("typescript")
    rust = engines.fetch("rust")
    python = engines.fetch("python")
    wasm = engines.fetch("wasm")
    asset = wasm["vendored_asset"]
    rows = [["Engine", "Release path", "Platforms and artifacts", "Notes"],
            ["Ruby", "`#{ruby['release_workflow']}` (metanorma/ci rubygems-release)",
             "RubyGems gem", "version dispatched through the workflow `next_version` input"],
            ["TypeScript", "`.github/workflows/publish.yml` (npm trusted publishing)",
             "npm package; node #{typescript['requirements'].to_s.delete_prefix('node ')}",
             "provenance publish; unscoped alias `#{typescript.dig('alias', 'package')}`"],
            ["Rust", "`.github/workflows/release.yml` (crates.io trusted publishing)",
             "crate; native binaries: #{rust['binary_targets'].join(', ')}",
             "binary matrix from `.github/workflows/release-binary.yml`"],
            ["Python", "`.github/workflows/publish.yml` (PyPI trusted publishing)",
             "#{python['wheel_targets'].size} wheels: #{python['wheel_targets'].join(', ')}",
             "manual dispatch; pending-publisher registration required"],
            ["WASM", "`.github/workflows/wasm.yml`",
             "CI artifact `#{wasm['artifact']}`; vendored asset in `plurimath-ts`",
             asset ? "#{asset['bytes']} bytes, sha256 `#{asset['sha256']}`, ABI #{asset['abi']}, max request #{asset['max_request_bytes']} bytes" : "no vendored asset manifest"]]
    lines << table("1,2,2,2", rows)
    lines << ""
  end

  def render_gaps(lines, evidence)
    typescript = evidence.dig("engines", "engines", "typescript")
    python = evidence.dig("engines", "engines", "python")
    wasm = evidence.dig("engines", "engines", "wasm")
    lines << "== Distribution gaps recorded from repository metadata"
    lines << ""
    if python["pending_publisher_required"]
      lines << "* *PyPI pending publisher.* `plurimath-python/.github/workflows/publish.yml`"
      lines << "  records that trusted publishing needs an owner-side pending-publisher"
      lines << "  registration on pypi.org for project `plurimath`, workflow `publish.yml`."
      lines << "  Publishing is manual dispatch only."
    end
    if typescript.dig("alias", "owner_registration_required")
      lines << "* *npm unscoped alias.* `plurimath-ts/.github/workflows/publish.yml`"
      lines << "  records that the first publish of the unscoped `plurimath` alias needs"
      lines << "  that name's trusted publisher registered on npmjs.com."
    end
    if wasm["published"] == false
      lines << "* *WASM package.* The WASM build is a CI artifact"
      lines << "  (`#{wasm['artifact']}`), not a published package; `plurimath-ts` vendors a"
      lines << "  pinned copy as `#{wasm.dig('vendored_asset', 'manifest')}`."
    end
    lines << "* *Registry state.* This report reads repository metadata only. It does"
    lines << "  not query RubyGems, npm, crates.io or PyPI, so it does not claim a"
    lines << "  version is live."
    lines << ""
  end

  def render_reproducing(lines)
    lines << "== Reproducing and refreshing"
    lines << ""
    lines << "[source,sh]"
    lines << "----"
    lines << "git submodule update --init submodules/plurimath-testsuite"
    lines << "bundle exec ruby scripts/conformance_report.rb --check"
    lines << "bundle exec ruby scripts/conformance_report.rb --output docs/conformance-report.adoc"
    lines << "bundle exec ruby scripts/conformance_report.rb --refresh-engines --engines-root .."
    lines << "----"
    lines << ""
    lines << "`--check` reads the pinned testsuite commit through git and compares the"
    lines << "generated page with the committed one. `--refresh-engines` rewrites"
    lines << "`scripts/conformance_engines.json` from the sibling engine checkouts and"
    lines << "records their commits."
    lines << ""
    lines << "== What remains"
    lines << ""
    lines << "* Cross-engine parity is referenced from the files that record it, not"
    lines << "  re-executed by this generator."
    lines << "* Per-runtime hot throughput and memory budgets for the TypeScript, Rust,"
    lines << "  Python and WASM engines are not measured here; this report covers the Ruby"
    lines << "  engine's benchmark and the manifests/CI records of the other engines."
    lines << "* The Ruby benchmark baseline in `scripts/benchmark_baseline.json` is a"
    lines << "  recorded ceiling on one machine, not a fixed-runner number."
    lines << ""
  end

  def table(cols, rows)
    out = "[cols=\"#{cols}\",options=\"header\"]\n|===\n"
    rows.each { |row| out << "| #{row.join(' | ')}\n" }
    out << "|===\n"
    out
  end
end

exit ConformanceReport.call(ARGV) if $PROGRAM_NAME == __FILE__
