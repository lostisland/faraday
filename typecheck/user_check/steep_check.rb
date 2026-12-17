# frozen_string_literal: true

require 'fileutils'
require 'yaml'

# The RBS half of typecheck/user_check/run: what a Steep user gets from the gem.
#
# 1. `rbs collection install` in the app (the configuration that `rbs collection init` writes), and
#    a check that the signatures of Faraday come from the gem itself (its `sig/` directory), not
#    from ruby/gem_rbs_collection;
# 2. `steep check` on the same samples as Sorbet, with the signatures of the classes that the
#    samples define (samples.rbs). Steep's diagnostics are not Sorbet's, so only the lines count:
#    - valid/*.rb must have no diagnostic;
#    - each line of invalid/*.rb with a `# error:` comment must have at least one, and no other
#      line may have any.
class SteepCheck
  # A diagnostic of Steep: `invalid/connection.rb:7:12: [error] Cannot pass a value of type ...`
  DIAGNOSTIC = %r{\A(?<file>(?:valid|invalid)/\S+\.rb):(?<line>\d+):\d+: \[(?<severity>\w+)\] (?<message>.*)\z}
  ID = /Diagnostic ID: (?<id>\S+)/
  EXPECTATION = /# error: /

  # What `rbs collection init` writes.
  COLLECTION = <<~YAML
    sources:
      - type: git
        name: ruby/gem_rbs_collection
        remote: https://github.com/ruby/gem_rbs_collection.git
        revision: main
        repo_dir: gems
    path: .gem_rbs_collection
  YAML

  # Steep's default level, like the Steepfile of Faraday, for code that users write.
  STEEPFILE = <<~RUBY
    D = Steep::Diagnostic

    target :samples do
      signature 'sig'
      check 'valid', 'invalid'
      configure_code_diagnostics(D::Ruby.default) do |hash|
        hash[D::Ruby::UnannotatedEmptyCollection] = nil
      end
    end
  RUBY

  Diagnostic = Data.define(:file, :line, :id, :message)

  def initialize(gem_app, samples)
    @gem_app = gem_app
    @app = gem_app.path
    @samples = samples
  end

  # Returns the lines of the summary.
  def run(step)
    [
      step.call('Install the RBS signatures (rbs collection install)') { install_collection },
      step.call('Type-check the samples with Steep') { check_samples }
    ]
  end

  private

  def install_collection
    File.write(File.join(@app, 'rbs_collection.yaml'), COLLECTION)
    @gem_app.bundle('exec', 'rbs', 'collection', 'install')
    lock = YAML.safe_load_file(File.join(@app, 'rbs_collection.lock.yaml'))
    faraday = lock.fetch('gems').find { |entry| entry['name'] == 'faraday' }
    source = faraday&.dig('source', 'type')
    unless source == 'rubygems'
      raise GemApp::Failed, "rbs collection takes the signatures of Faraday from #{source.inspect}, not from the gem"
    end

    "rbs collection: faraday #{faraday['version']} from the gem's sig/"
  end

  def check_samples
    FileUtils.mkdir_p(File.join(@app, 'sig'))
    FileUtils.cp(File.join(@samples, 'samples.rbs'), File.join(@app, 'sig'))
    File.write(File.join(@app, 'Steepfile'), STEEPFILE)
    env = @gem_app.bundle_env.merge('NO_COLOR' => '1')
    out, = @gem_app.sh('bundle', 'exec', 'steep', 'check', env: env, chdir: @app, allow_failure: true)
    problems = compare(expected_lines, parse(out))
    unless problems.empty?
      raise GemApp::Failed, "Steep does not report what the samples expect:\n#{problems.join("\n")}"
    end

    steep = @gem_app.versions['steep']
    "steep #{steep}: valid samples without a diagnostic, all #{expected_lines.size} invalid lines reported"
  end

  def expected_lines
    @expected_lines ||= Dir[File.join(@app, 'invalid', '*.rb')].flat_map do |file|
      name = file.delete_prefix("#{@app}/")
      File.readlines(file).each_with_index.filter_map { |text, index| [name, index + 1] if EXPECTATION.match?(text) }
    end
  end

  def parse(output)
    lines = output.gsub(/\e\[[\d;]*m/, '').lines.map(&:chomp)
    diagnostics = lines.each_with_index.filter_map do |text, index|
      match = DIAGNOSTIC.match(text)
      next unless match

      following = lines[(index + 1)..].take_while { |line| !DIAGNOSTIC.match?(line) }
      id = following.join("\n")[ID, :id]
      Diagnostic.new(file: match[:file], line: match[:line].to_i, id: id, message: match[:message])
    end
    check_count(lines, diagnostics)
    diagnostics
  end

  # Fails when the output is not the end of a normal run, so that a crash cannot pass as "no error".
  def check_count(lines, diagnostics)
    return if diagnostics.empty? && lines.any? { |line| line.start_with?('No type error detected') }

    count = lines.join("\n")[/Detected (\d+) problems? from/, 1]
    raise GemApp::Failed, "Steep did not finish normally:\n#{lines.join("\n")}" unless count
    return if count.to_i == diagnostics.size

    raise GemApp::Failed, "Could not parse all #{count} diagnostics of Steep:\n#{lines.join("\n")}"
  end

  def compare(expected, reported)
    reported_lines = reported.map { |d| [d.file, d.line] }
    missing = (expected - reported_lines).map { |file, line| "  missing: #{file}:#{line} should have a diagnostic" }
    unexpected = reported.reject { |d| expected.include?([d.file, d.line]) }.map do |d|
      "  unexpected: #{d.file}:#{d.line}: #{d.message} (#{d.id})"
    end
    missing + unexpected
  end
end
