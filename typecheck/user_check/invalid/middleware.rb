# typed: true
# frozen_string_literal: true

require 'faraday'

# Reads the status of the response
class StatusMiddleware < Faraday::Middleware
  extend T::Sig

  sig { params(env: Faraday::Env).void }
  def on_complete(env)
    # The status is nil until the adapter has answered
    puts 'failed' if env.status >= 400 # error: 7003 Method `>=` does not exist on `NilClass`
    # `url` is a URI, not a String
    puts env.url.upcase # error: 7003 Method `upcase` does not exist on `URI::Generic`
  end
end

# The options of a middleware are a Hash
StatusMiddleware.new(nil, 'timeout') # error: 7002 Expected `T::Hash[T.untyped, T.untyped]`
# Registered by key
Faraday::Middleware.register_middleware('status', StatusMiddleware) # error: 7004 Too many positional arguments
