# typed: true
# frozen_string_literal: true

# docs/customization/*.md: options on a connection and on a request

require 'faraday'

request_options = {
  params_encoder: Faraday::FlatParamsEncoder,
  timeout: 5
}

conn = Faraday.new(request: request_options) do |faraday|
  faraday.request :url_encoded
end

# You can then override them on a per-request basis.
conn.get('/foo') do |req|
  req.options.timeout = 10
  req.options.open_timeout = 2
  req.options.on_data = proc { |chunk, size| puts "#{chunk.size} #{size}" }
  req.options.proxy&.update(uri: 'http://proxy2.example.com:8080')
end

ssl_options = {
  ca_file: '/path/to/ca_file',
  min_version: :TLS1_2
}
Faraday.new(ssl: ssl_options)

proxy_options = {
  uri: 'http://proxy.example.com:8080',
  user: 'username',
  password: 'password'
}
proxied = Faraday.new(proxy: proxy_options)
puts proxied.proxy&.uri&.host
puts proxied.options.timeout.inspect
puts proxied.ssl.verify?
