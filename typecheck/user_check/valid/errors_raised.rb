# typed: true
# frozen_string_literal: true

# docs/getting-started/quick-start.md and docs/middleware/included/raising-errors.md

require 'faraday'

conn = Faraday.new(url: 'http://httpbingo.org') do |builder|
  builder.response :raise_error
  builder.adapter :test do |stub|
    stub.get('/wrong-url') { [404, {}, 'not found'] }
    stub.post('post') { [500, {}, 'boom'] }
  end
end

begin
  response = conn.post('post', { payload: 'this ruby hash will become JSON' })
  # Here you can assume the request was successful
  puts response.body
rescue Faraday::Error => e
  # You can handle errors here (4xx/5xx responses, timeouts, etc.)
  puts e.response[:status]
  puts e.response[:body]
end

begin
  conn.get('/wrong-url')
rescue Faraday::ResourceNotFound => e
  puts e.response_status
  puts e.response_headers
  puts e.response_body
rescue Faraday::TimeoutError, Faraday::ConnectionFailed => e
  puts e.message
rescue Faraday::ClientError, Faraday::ServerError => e
  puts e.response_status.inspect
end
