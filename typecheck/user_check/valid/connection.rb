# typed: true
# frozen_string_literal: true

# docs/getting-started/quick-start.md and docs/middleware/index.md: connections, verbs and responses

require 'faraday'
require 'json'

# Quick requests
response = Faraday.get('http://httpbingo.org')
puts response.body
puts Faraday.post('http://httpbingo.org/post', 'boom=zap').success?
puts Faraday.get('http://httpbingo.org') { |req| req.params['q'] = '1' }.finished?

# A connection with defaults
conn = Faraday.new(
  url: 'http://httpbingo.org',
  params: { param: '1' },
  headers: { 'Content-Type' => 'application/json' }
)
conn.headers['Accept'] = 'application/json'
conn.params['page'] = 1
conn.options.timeout = 5
conn.request :authorization, 'Bearer', 'token'
conn.set_basic_auth('user', 'password')
conn.url_prefix = 'http://example.com/api'
puts conn.url_prefix.host
puts conn.build_url('/users', { id: 1 })
conn.close

# Verbs without a body: get, head, delete, trace
puts conn.get('get', { boom: 'zap' }, { 'User-Agent' => 'myapp' }).status.inspect
puts conn.get.body
puts conn.get('/path').headers['content-type']
conn.head('/status')
conn.delete('/users/1')
conn.trace('/echo')
conn.get(URI('http://httpbingo.org/get'))

# Verbs with a body: post, put, patch
conn.post('post', 'boom=zap')
conn.post('post', '{"boom": "zap"}', 'Content-Type' => 'application/json')
conn.post('post', boom: 'zap')
conn.put('/users/1', { name: 'ada' }.to_json)
conn.patch('/users/1') { |req| req.body = '{}' }

# The block of a verb yields the request
posted = conn.post('/post') do |req|
  req.params['limit'] = 100
  req.headers['Content-Type'] = 'application/json'
  req.body = { query: 'chunky bacon' }.to_json
  req.options.timeout = 10
  req.url('/other', { page: 2 })
end
puts posted.status.inspect

# The response
status = posted.status
puts 'ok' if status && status >= 200 && status < 300
puts posted.success?
puts posted.reason_phrase.inspect
puts posted.headers['Content-Type']
# Headers are found by Symbol and in any case, and their names are Strings
puts posted.headers[:content_type]
puts posted.headers.fetch(:content_type, 'text/plain')
puts posted.headers.key?(:content_type)
puts posted.headers.values_at(:content_type, 'accept').inspect
puts posted.headers.except(:content_type).keys.inspect
posted.headers.each_key { |name| puts name.downcase }
puts posted.headers.to_h.keys.map(&:downcase)
puts posted.body.to_s.length
puts posted.url&.host
puts posted.env.url.host
puts posted.env.request_headers['Accept']
posted.on_complete { |env| puts env.status.inspect }

# Middleware in a block
Faraday.new(url: 'http://httpbingo.org') do |builder|
  builder.request :authorization, 'Bearer', -> { 'token' }
  builder.request :json
  builder.response :json
  builder.response :raise_error
  builder.response :logger
  builder.adapter :net_http
end

Faraday.new do |f|
  f.request :url_encoded
  f.response :logger, nil, { headers: true, bodies: true, errors: true }
  f.response :logger do |logger|
    logger.filter(/(api_key=)([^&]+)/, '\1[REMOVED]')
  end
  f.use Faraday::Response::RaiseError
  f.adapter :net_http
end

# Defaults
Faraday.default_adapter = :net_http
Faraday.default_connection = Faraday.new do |c|
  c.request :url_encoded
  c.response :logger
  c.adapter Faraday.default_adapter
end
