# typed: true
# frozen_string_literal: true

require 'faraday'

app = ->(env) { puts env }

# The type of an authorization is a String or a Symbol
Faraday::Request::Authorization.new(app, 42, 'token') # error: 7002 for argument `type`
# The options of the logger are a Hash
Faraday::Response::Logger.new(app, nil, 'bodies') # error: 7002 for argument `options`
# `preserve_raw` is a boolean
Faraday::Response::Json.new(app, preserve_raw: 'yes') # error: 7002 for argument `preserve_raw`

# A formatter needs its options
Faraday::Logging::Formatter.new(logger: nil) # error: 7004 Missing required keyword argument `options`

# A formatter formats a Faraday::Env
class BadFormatter < Faraday::Logging::Formatter
  extend T::Sig

  sig { params(env: Faraday::Env).void }
  def request(env)
    info('Request') { env.nope } # error: 7003 Method `nope` does not exist on `Faraday::Env`
  end
end
