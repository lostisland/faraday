# typed: true
# frozen_string_literal: true

# docs/middleware/custom-middleware.md and docs/getting-started/env-object.md: a middleware of your own

require 'faraday'

# on_request and on_complete are the hooks the documentation recommends. The `sig`s are the
# user's own: Sorbet does not take the type of `env` from Faraday.
class RequestIdMiddleware < Faraday::Middleware
  extend T::Sig

  DEFAULT_OPTIONS = { header: 'X-Request-Id' }.freeze

  sig { params(env: Faraday::Env).void }
  def on_request(env)
    # The request side of the env is always set: no nil check needed
    puts env.url.host
    puts env.method
    env.request_headers[options[:header]] = 'abc-123'
    env[:trace_id] = 'abc-123'
    env.request.timeout = 5
    env.ssl.verify = true
  end

  sig { params(env: Faraday::Env).void }
  def on_complete(env)
    # The response side is nil until the adapter has answered, so Sorbet wants it handled
    status = env.status
    puts 'failed' if status && status >= 400
    puts env.response_headers&.[]('Content-Type')
    puts env.reason_phrase.inspect
    puts env.success?
    puts env.body
  end
end

# `call` can be overridden to wrap the request
class TimingMiddleware < Faraday::Middleware
  extend T::Sig

  sig { params(request_env: Faraday::Env).returns(Faraday::Response) }
  def call(request_env)
    started = Time.now
    @app.call(request_env).on_complete do |response_env|
      puts "#{request_env.method} #{request_env.url} #{response_env.status} #{Time.now - started}"
    end
  end
end

# A middleware without any `sig` is fine too, and so are options and registration
class FooMiddleware < Faraday::Middleware
  def on_request(_env)
    puts options[:foo]
  end
end

Faraday::Middleware.register_middleware(foo: FooMiddleware)
Faraday::Middleware.default_options = {}
FooMiddleware.new(nil, foo: 'bar').close
FooMiddleware.new(->(env) { puts env }, { foo: 'bar' }).close
puts FooMiddleware.default_options.keys
