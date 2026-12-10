# frozen_string_literal: true

source 'https://rubygems.org'

# Even though we don't officially support JRuby, this dependency makes Faraday
# compatible with it, so we're leaving it in for jruby users to use it.
gem 'jruby-openssl', '~> 0.11.0', platforms: :jruby

group :development, :test do
  gem 'bake-test-external'
  gem 'coveralls_reborn', require: false
  gem 'pry'
  gem 'rack', '~> 3.0'
  gem 'rake'
  gem 'rspec', '~> 3.7'
  gem 'rspec_junit_formatter', '~> 0.4'
  gem 'simplecov'
  gem 'webmock', '~> 4.0'
end

group :development, :lint do
  gem 'racc', '~> 1.7' # for RuboCop, on Ruby 3.3
  gem 'rbs', require: false, platforms: :mri # yard/rbs_comments.rb reads the type signatures with it
  gem 'rubocop'
  gem 'rubocop-packaging'
  gem 'rubocop-performance'
  gem 'rubocop-rake'
  gem 'yard-junk'
end

# Lets `bundle exec srb tc` and editors' Sorbet LSP run with this bundle. CI runs Sorbet with
# typecheck/Gemfile instead, which pins the versions, so CI installs without this group.
group :typecheck do
  gem 'sorbet', require: false, platforms: :mri
  # Tapioca needs Ruby >= 3.3. Without it in the bundle, srb also loads the rbi/ folders of the
  # bundled gems, and the Sorbet LSP refuses to start with more than one input directory.
  gem 'tapioca', '>= 0.20', require: false, platforms: :mri if RUBY_VERSION >= '3.3'
end

gemspec
