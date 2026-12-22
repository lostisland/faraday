# typed: true
# frozen_string_literal: true

require 'faraday'

# Faraday::Utils extends itself, so its helpers (build_query, parse_query, escape, ...) are exported
# with their signatures. The wrong calls are in invalid/utils.rb.

# Headers are case-insensitive and keep their original spelling
headers = Faraday::Utils::Headers.new('Content-Type' => 'application/json')
headers['Accept'] = 'text/plain'
puts headers['accept']
puts headers.key?('ACCEPT')
puts headers.key?(:accept)
puts headers.store(:accept, 'text/html')
headers.delete('accept')
headers.update('X-Request-Id' => '1')
headers.parse("Content-Length: 12\r\nVia: 1.1 proxy\r\n")
puts headers.to_hash.keys
headers['Set-Cookie'] = ['a=1', 'b=2']
puts headers.get_all('Set-Cookie')
puts headers.get_all(:set_cookie)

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
