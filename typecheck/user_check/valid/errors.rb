# typed: true
# frozen_string_literal: true

# docs/getting-started/errors.md: the errors Faraday raises

require 'faraday'

def handle(error)
  case error
  when Faraday::TimeoutError then puts 'timeout'
  when Faraday::ConnectionFailed, Faraday::SSLError then puts 'connection'
  when Faraday::ClientError then puts error.response_status
  end
end

begin
  raise Faraday::ConnectionFailed, 'refused'
rescue Faraday::Error => e
  puts e.message
  puts e.wrapped_exception&.message
  puts e.response_status.to_i + 1
  puts e.response_headers&.size
  puts e.response_body
  handle(e)
end

# `response` is the Hash built by the raise_error middleware (or a response, or an env)
begin
  raise Faraday::ServerError.new('boom', { status: 503, headers: {}, body: 'down' })
rescue Faraday::Error => e
  puts e.response[:status]
  puts e.response&.fetch(:body)
end
