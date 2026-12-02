# typed: true
# frozen_string_literal: true

# docs/customization/request-options.md, ssl-options.md and proxy-options.md, on the objects
# that a connection or a request exposes.

require 'faraday'

request_options = Faraday::RequestOptions.new(timeout: 5, params_encoder: Faraday::FlatParamsEncoder)
request_options.open_timeout = 2.5
request_options.read_timeout = nil
request_options.context = { trace_id: 'abc' }
timeout = request_options.timeout
puts timeout + 1 if timeout
puts request_options.stream_response?

ssl_options = Faraday::SSLOptions.new(ca_file: '/path/to/ca_file', min_version: :TLS1_2)
ssl_options.verify = false
ssl_options.verify_depth = 3
puts ssl_options.ca_file
puts ssl_options.verify?

proxy_options = Faraday::ProxyOptions.from('http://user:pass@proxy.example.com:8080')
proxy_options.update(uri: 'http://proxy2.example.com:8080')
proxy_options.user = 'username'
puts proxy_options.uri&.host
puts proxy_options.user.to_s.upcase

connection_options = Faraday::ConnectionOptions.new(request: request_options, ssl: ssl_options)
connection_options.url = 'https://example.com'
connection_options.proxy = 'http://proxy.example.com:8080'
puts connection_options.request.timeout.inspect
puts connection_options.ssl.verify?

# Options built from a Hash or a copy of another one
copy = request_options.deep_dup
merged = request_options.merge(timeout: 10)
puts copy.to_hash.size + merged.to_hash.size
