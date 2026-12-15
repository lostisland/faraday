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

  # Sorbet checks lib/ in depth; Steep's lenient level reports a body that does not match its signature.
  # Sorbet's casts (`#: as !nil`, `#: as instance`) mean nothing to Steep, so the methods that need one
  # carry a `# steep:ignore` with the diagnostic.
  configure_code_diagnostics(D::Ruby.lenient)
end
