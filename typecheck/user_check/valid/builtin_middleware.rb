# typed: true
# frozen_string_literal: true

# docs/middleware/included/*.md: the middleware that ships with Faraday

require 'faraday'
require 'logger'

# A custom log formatter (docs/middleware/included/logging.md). `info` and the other levels are
# delegated to the logger.
class MyFormatter < Faraday::Logging::Formatter
  extend T::Sig

  sig { params(env: Faraday::Env).void }
  def request(env)
    info('Request') { "Sending #{env.method} #{env.url}" }
  end

  sig { params(env: Faraday::Env).void }
  def response(env)
    info('Response') { "Received #{env.status.inspect}" }
  end

  sig { params(exc: Exception).void }
  def exception(exc)
    info('Error') { exc.message }
  end
end

app = ->(env) { puts env }

# Options of the middleware, as documented
Faraday::Response::RaiseError.default_options = { include_request: false }
Faraday::Request::Authorization.new(app, 'Bearer', 'authentication-token')
Faraday::Request::Authorization.new(app, :basic, 'username', 'password')
Faraday::Request::Authorization.new(app, 'Bearer', -> { 'token' })
Faraday::Request::Json.new(app, { encoder: [JSON, :dump] })
Faraday::Request::UrlEncoded.new(app)
Faraday::Request::Instrumentation.new(app, name: 'custom_name')
Faraday::Response::Json.new(app, parser_options: { symbolize_names: true }, content_type: [/\bjson$/, 'text/x-json'],
                                 preserve_raw: true)
Faraday::Response::Logger.new(app, Logger.new($stdout), formatter: MyFormatter, bodies: true) do |logger|
  logger.filter(/(api_key=)([^&]+)/, '\1[REMOVED]')
end
Faraday::Response::Logger.new(app, nil, { bodies: { request: false, response: true }, log_level: :debug })
puts Faraday::Request::UrlEncoded.mime_type
