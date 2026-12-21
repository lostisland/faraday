# frozen_string_literal: true

# Fails if typecheck/Gemfile does not list exactly the runtime dependencies of
# faraday.gemspec, with the same requirements, so that Tapioca makes their RBIs.
#
#   BUNDLE_GEMFILE=typecheck/Gemfile bundle exec ruby typecheck/check_dependencies.rb

require 'bundler'

TOOLS = %w[sorbet steep tapioca].freeze

gemspec = Gem::Specification.load(File.expand_path('../faraday.gemspec', __dir__))
expected = gemspec.runtime_dependencies.to_h { |dep| [dep.name, dep.requirement] }
actual = Bundler.definition.dependencies.reject { |dep| TOOLS.include?(dep.name) }
                .to_h { |dep| [dep.name, dep.requirement] }

exit if actual == expected

warn 'typecheck/Gemfile must list the runtime dependencies of faraday.gemspec:'
(expected.keys | actual.keys).sort.each do |name|
  next if expected[name] == actual[name]

  warn "  #{name}: faraday.gemspec has #{expected[name] || 'none'}, typecheck/Gemfile has #{actual[name] || 'none'}"
end
exit 1
