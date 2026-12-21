# typed: true
# frozen_string_literal: true

require 'faraday'

# The next app of a middleware takes an Env and returns a Response
class BrokenMiddleware < Faraday::Middleware
  extend T::Sig

  sig { params(env: Faraday::Env).returns(Faraday::Response) }
  def call(env)
    app.call(env.url) # error: 7002 Expected `Faraday::Env` but found `URI::Generic`
    puts app.call(env).nope # error: 7003 Method `nope` does not exist on `Faraday::Response`
    app.call(env)
  end

  # On one line, because Steep reports a wrong return type on the `def` and Sorbet on the body
  # rubocop:disable Style/CommentedKeyword
  sig { params(env: Faraday::Env).returns(Faraday::Response) }
  def status_only(env) = app.call(env).status # error: 7005 Expected `Faraday::Response` but found `T.nilable(Integer)`
  # rubocop:enable Style/CommentedKeyword
end

# So does the app of a stack
conn = Faraday.new(url: 'http://httpbingo.org')
conn.app.call('/users') # error: 7002 Expected `Faraday::Env` but found `String("/users")`
puts conn.builder.app.call(Faraday::Env.new).nope # error: 7003 Method `nope` does not exist on `Faraday::Response`

# The params encoder of a request is nil until someone sets one
options = Faraday::RequestOptions.new
puts options.params_encoder.encode(a: 1) # error: 7003 Method `encode` does not exist on `NilClass`
puts conn.get('/users').env.params_encoder.decode('a=1') # error: 7003 Method `decode` does not exist on `NilClass`
# The default one is always there, and it decodes a String
puts Faraday::Utils.default_params_encoder.decode(:a) # error: 7002 Expected `T.nilable(String)` but found `Symbol(:a)`
puts Faraday::Utils.default_params_encoder.encode # error: 7004 Not enough arguments provided
