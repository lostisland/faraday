# typed: true
# frozen_string_literal: true

# Faraday::App and Faraday::ParamsEncoder are the types of what Faraday returns: the next app of a
# middleware, the app of a stack, a params encoder. Nothing has to include them to be accepted.
# The wrong calls are in invalid/interfaces.rb.

require 'faraday'

# `app` is the next app of the stack: its `call` takes an Env and returns a Response
class TimingMiddleware < Faraday::Middleware
  extend T::Sig

  sig { params(env: Faraday::Env).returns(Faraday::Response) }
  def call(env)
    started = Time.now
    response = app.call(env)
    puts "#{response.status} #{Time.now - started}"
    # It is an object like any other
    puts app.inspect if app.respond_to?(:close)
    response
  end
end

# A class that does not inherit from Faraday::Middleware can say that it is an app. Its own `sig`
# needs no `override`. The app it receives is left untyped: a `sig` is checked when the code runs,
# and the next app of a stack does not have to include Faraday::App (PlainApp below does not).
class CountingApp
  extend T::Sig
  include Faraday::App

  sig { params(app: T.untyped).void }
  def initialize(app)
    @app = app
    @count = T.let(0, Integer)
  end

  sig { params(env: Faraday::Env).returns(Faraday::Response) }
  def call(env)
    @count += 1
    @app.call(env)
  end
end

# A class that says nothing is accepted too: the methods that take an app or a middleware class
# do not ask for the interface.
class PlainApp
  def initialize(app)
    @app = app
  end

  def call(env)
    @app.call(env)
  end
end

conn = Faraday.new(url: 'http://httpbingo.org') do |f|
  f.use TimingMiddleware
  f.use CountingApp
  f.use PlainApp
end
puts conn.app.call(Faraday::Env.new).status
puts conn.builder.app.call(Faraday::Env.new).success?
puts conn.builder.to_app.inspect
puts(conn.builder.handlers.map { |handler| handler.build.call(Faraday::Env.new).status })
TimingMiddleware.new(->(env) { env.response || Faraday::Response.new }).close
TimingMiddleware.new(PlainApp.new(nil)).close

# A params encoder that says what it is...
module CommaEncoder
  extend Faraday::ParamsEncoder

  def self.encode(params)
    params.map { |key, value| "#{key}=#{Array(value).join(',')}" }.join('&')
  end

  def self.decode(query)
    query.to_s.split('&').to_h { |pair| pair.split('=', 2) } # steep:ignore BlockBodyTypeMismatch
  end
end

# ... and one that does not: both are accepted
class DuckEncoder
  def encode(params)
    params.to_a.join
  end

  def decode(_query)
    {}
  end
end

conn.options.params_encoder = CommaEncoder
conn.options.params_encoder = DuckEncoder.new
conn.options.params_encoder = nil
Faraday::Utils.default_params_encoder = Faraday::FlatParamsEncoder
Faraday::Utils.default_params_encoder = DuckEncoder.new
Faraday.new(request: { params_encoder: Faraday::FlatParamsEncoder })
Faraday::RequestOptions.new(params_encoder: DuckEncoder.new)

# The encoder of a request is nil until someone sets one
options = Faraday::RequestOptions.new
encoder = options.params_encoder
puts encoder.encode(a: [1, 2]) if encoder
puts options.params_encoder.nil?
puts (options.params_encoder || Faraday::Utils.default_params_encoder).decode('a=1')&.keys
puts conn.get('/users').env.params_encoder&.decode('a=1')&.keys
puts Faraday::Utils.default_params_encoder.encode(a: 1)&.length
puts Faraday::NestedParamsEncoder.decode('a[b]=1')&.keys
Faraday::NestedParamsEncoder.sort_params = false
