# frozen_string_literal: true

require 'bundler'
require 'fileutils'
require 'open3'
require 'rubygems/package'

# A new app that depends on the built Faraday gem, with the RBI that Tapioca makes for it: what a
# user's Sorbet project gets. It has Steep too, for what an RBS user gets. typecheck/user_check/run
# type-checks sample code there, and typecheck/rbs/generate prints that RBI as RBS.
#
# The versions of sorbet, tapioca and their dependencies are those of typecheck/Gemfile.lock: the
# app starts from a copy of that lockfile, so Dependabot updates move these checks too, and
# `install` fails if bundler changes one. It needs Ruby >= 3.3 (Tapioca), no bundle of this
# checkout, and network access to rubygems.org.
class GemApp
  # Raised for every failed step, its message is what the person running the script reads.
  class Failed < StandardError; end

  ROOT = File.expand_path('..', __dir__)
  LOCKFILE = File.join(ROOT, 'typecheck', 'Gemfile.lock')

  attr_reader :path, :source, :version, :files

  # dir: an empty directory, which the app and the unpacked gem go into.
  def initialize(dir)
    @dir = dir
    @path = File.join(dir, 'app')
  end

  # The gem, as `gem build` packages it.
  def build_gem
    sh('gem', 'build', 'faraday.gemspec', '--output', File.join(@dir, 'faraday.gem'), chdir: ROOT)
    @package = Gem::Package.new(File.join(@dir, 'faraday.gem'))
    @files = @package.spec.files
    fixtures = @files.grep(%r{\A(typecheck|sorbet)/})
    raise Failed, "The gem packages files that are not part of it: #{fixtures.join(', ')}" unless fixtures.empty?

    @version = @package.spec.version.to_s
  end

  # An app whose Gemfile points to the *unpacked* gem: the same files a user gets, without
  # the checkout around them. (`gem 'faraday', version` would fetch the release of that
  # version from rubygems.org, which is not what we want to test.)
  def make_app
    @source = File.join(@dir, "faraday-#{@version}")
    @package.extract_files(@source)
    File.write(File.join(@source, 'faraday.gemspec'), @package.spec.to_ruby)
    FileUtils.mkdir_p(@path)
    File.write(File.join(@path, 'Gemfile'), gemfile)
    FileUtils.cp(LOCKFILE, File.join(@path, 'Gemfile.lock'))
  end

  def install
    bundle('install')
    locked = lockfile_versions(LOCKFILE)
    changed = versions.select { |name, version| locked[name] && locked[name] != version }
    raise Failed, "Bundler changed versions of typecheck/Gemfile.lock: #{changed.inspect}" unless changed.empty?
  end

  # What a user does. `tapioca init` also pulls annotations from rbi-central on GitHub
  # (sorbet/rbi/annotations), which these checks do not use: they test Faraday's own signatures.
  def run_tapioca
    bundle('exec', 'tapioca', 'configure')
    bundle('exec', 'tapioca', 'gem')
    raise Failed, "Tapioca did not make #{File.basename(rbi)}" unless File.exist?(rbi)
  end

  # The RBI of Faraday, with the signatures of rbi/faraday.rbi merged in.
  def rbi
    File.join(@path, 'sorbet', 'rbi', 'gems', "faraday@#{@version}.rbi")
  end

  # The gems installed in the app, by name.
  def versions
    lockfile_versions(File.join(@path, 'Gemfile.lock'))
  end

  def bundle(*args)
    sh('bundle', *args, env: bundle_env, chdir: @path).first
  end

  # Commands run in the environment of the app, not of whatever bundle started the script, and
  # with the locale that Spoom (used by Tapioca) needs for UTF-8 comments.
  def bundle_env
    { 'LANG' => 'C.UTF-8', 'LC_ALL' => 'C.UTF-8', 'BUNDLE_FROZEN' => 'false', 'BUNDLE_DEPLOYMENT' => 'false' }
  end

  def sh(*command, env: {}, chdir: nil, allow_failure: false)
    output = nil
    status = nil
    Bundler.with_unbundled_env do
      output, status = Open3.capture2e(env, *command, chdir: chdir || Dir.pwd)
    end
    raise Failed, "`#{command.join(' ')}` failed:\n#{output}" unless status.success? || allow_failure

    [output, status]
  end

  private

  def gemfile
    <<~GEMFILE
      source 'https://rubygems.org'

      gem 'faraday', path: '#{@source}'
      gem 'sorbet-runtime'
      gem 'sorbet', require: false
      gem 'tapioca', '>= 0.20', require: false
      gem 'steep', require: false
    GEMFILE
  end

  # The lockfile of the app has a `PATH` source (the unpacked gem), which Bundler resolves against
  # the root of a bundle: parse it from inside the app, so that this works from any directory.
  def lockfile_versions(lockfile)
    Dir.chdir(@path) do
      Bundler::LockfileParser.new(File.read(lockfile)).specs.to_h { |spec| [spec.name, spec.version.to_s] }
    end
  end
end
