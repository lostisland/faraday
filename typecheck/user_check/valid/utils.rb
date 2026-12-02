# typed: true
# frozen_string_literal: true

require 'faraday'

# The module functions of Faraday::Utils (build_query, parse_query, escape, ...) have no signature in
# the RBI that Tapioca makes: it exports the singleton methods of a `module_function` without one.
# For users these calls are untyped, so this sample proves that they exist, not what they accept.
# The signatures of the instance copies are checked by `srb tc` of lib/. Headers and ParamsHash
# below are classes: their signatures are exported, and checked here.

# Headers are case-insensitive and keep their original spelling
headers = Faraday::Utils::Headers.new('Content-Type' => 'application/json')
headers['Accept'] = 'text/plain'
puts headers['accept']
puts headers.key?('ACCEPT')
headers.delete('accept')
headers.update('X-Request-Id' => '1')
headers.parse("Content-Length: 12\r\nVia: 1.1 proxy\r\n")
puts headers.to_hash.keys

# Query strings
puts Faraday::Utils.build_nested_query(a: [1, 2], b: { c: 'd' })
params = Faraday::Utils.parse_query('a=1&b=2')
puts params&.fetch('a')
puts Faraday::Utils.basic_header_from('user', 'password')
puts Faraday::Utils.escape('a b c')
puts Faraday::Utils.unescape('a%20b')

params_hash = Faraday::Utils::ParamsHash.new
params_hash['page'] = 2
params_hash.merge_query('sort=asc')
puts params_hash.to_query
