# typed: true
# frozen_string_literal: true

# docs/middleware/index.md and docs/advanced/: the middleware stack, built by hand. The methods of
# RackBuilder that pass their arguments on cannot have a signature in Faraday's source: theirs come
# from the rbi/faraday.rbi file of the gem, like those of a few methods of Headers and ParamsHash.
# The wrong calls are in invalid/stack.rb.

require 'faraday'
require 'logger'

class FirstMiddleware < Faraday::Middleware; end
class SecondMiddleware < Faraday::Middleware; end
Faraday::Middleware.register_middleware(first: FirstMiddleware)

# A module with `new` is a middleware class too
module MiddlewareFactory
  def self.new(app, *_args)
    FirstMiddleware.new(app)
  end
end

builder = Faraday::RackBuilder.new do |stack|
  stack.use FirstMiddleware
  stack.use FirstMiddleware, { retries: 2 }
  stack.use(SecondMiddleware, timeout: 5) { |config| puts config }
  stack.use MiddlewareFactory
  stack.use :first
  stack.request :json
  stack.request :authorization, 'Bearer', 'token'
  stack.response :json, content_type: /\bjson$/
  stack.response :logger, Logger.new($stdout), { headers: false } do |logger|
    logger.filter(/(Authorization: )(.+)/, '\1[REMOVED]')
  end
  stack.adapter :test
end

builder.insert 0, SecondMiddleware
builder.insert FirstMiddleware, SecondMiddleware, { timeout: 5 }
builder.insert_before 'FirstMiddleware', SecondMiddleware
builder.insert_before builder.handlers.first || 0, SecondMiddleware
builder.insert_after FirstMiddleware, SecondMiddleware
builder.swap 0, FirstMiddleware
builder.swap(SecondMiddleware, FirstMiddleware) { |config| puts config }
builder.delete FirstMiddleware
puts builder.handlers.map(&:name)

# The lookups of Headers and ParamsHash that take a default or a block
headers = Faraday::Utils::Headers.new('Content-Type' => 'application/json', 'X-Trace' => '1')
puts headers.fetch('content-type')
puts headers.fetch(:accept, 'text/plain')
puts headers.fetch('Accept') { |key| "no #{key.downcase}" }
puts headers.delete_if { |key, _value| key.start_with?('X-') }.keys
puts headers.keep_if { |_key, value| value }.to_hash.size
puts headers.select! { |key, _value| key.length > 3 }&.keys
puts headers.filter! { |key, _value| key.length > 3 }.inspect
puts headers.reject! { |_key, value| value == '' }&.keys
puts(headers.delete_if.map { |key, _value| key.upcase })
puts headers.each_key.map(&:upcase)

params = Faraday::Utils::ParamsHash[page: 2]
puts params.fetch(:page)
puts params.fetch('sort', 'asc')
puts params.fetch(:order) { |key| "no #{key.upcase}" }
puts params.keys.map(&:upcase)
params.each { |key, value| puts "#{key.upcase}=#{value}" }
puts Faraday.new(params: { page: 1 }).params.each_key.map(&:length)

# The logger methods of the formatter of the logger middleware
formatter = Faraday::Logging::Formatter.new(logger: Logger.new($stdout), options: {})
formatter.info('request') { 'GET /users' }
formatter.debug('headers')
formatter.warn { 'slow' }
