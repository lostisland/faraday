# frozen_string_literal: true

# Steep checks lib/ against sig/faraday.rbs, the signatures that the gem ships for RBS users (generated
# from the RBS comments in lib/ by typecheck/rbs/generate). See "Type Checking" in .github/CONTRIBUTING.md.
#
#   BUNDLE_GEMFILE=typecheck/Gemfile bundle exec steep check
D = Steep::Diagnostic

target :lib do
  check 'lib'
  signature 'sig'

  # The stdlib libraries of sig/manifest.yaml, and the ones lib/ uses on top.
  library 'forwardable', 'logger', 'openssl', 'uri'
  library 'base64', 'cgi', 'json', 'monitor', 'net-http', 'securerandom', 'zlib'

  # Steep's default level, without the warning for an empty `[]` or `{}` that has no type annotation:
  # Sorbet already knows their types (from the signature, or from a `#:` on a frozen constant, which
  # Steep cannot read through `.freeze`). See "RBS signatures" in .github/CONTRIBUTING.md for the
  # annotations that Steep needs on top of Sorbet's.
  configure_code_diagnostics(D::Ruby.default) do |hash|
    hash[D::Ruby::UnannotatedEmptyCollection] = nil
  end
end
