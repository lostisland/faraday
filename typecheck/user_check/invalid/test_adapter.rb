# typed: true
# frozen_string_literal: true

require 'faraday'

stubs = Faraday::Adapter::Test::Stubs.new

# A path is a String, a Regexp or a URI
stubs.get(:tamago) { |_env| [200, {}, 'egg'] } # error: 7002 for argument `path`
# A stub answers with [status, headers, body], not a String
stubs.get('/ebi') { |_env| 'shrimp' } # error: 7005 for block result type
# Strict mode is a boolean
stubs.strict_mode = 'yes' # error: 7002 Assigning a value to `value`
