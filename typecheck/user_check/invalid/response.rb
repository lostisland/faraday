# typed: true
# frozen_string_literal: true

require 'faraday'

conn = Faraday.new(url: 'http://httpbingo.org')
response = conn.get('/users')

# `Response` has no `code`
puts response.code # error: 7003 Method `code` does not exist on `Faraday::Response`
# The status is nil until the adapter has answered (a parallel request, for example)
puts 'failed' if response.status >= 400 # error: 7003 Method `>=` does not exist on `NilClass`
# So is the reason phrase
puts response.reason_phrase.upcase # error: 7003 Method `upcase` does not exist on `NilClass`
# `success?` is a question, not an attribute
puts response.success # error: 7003 Method `success` does not exist on `Faraday::Response`
# The names of the headers are Strings
response.headers.each_key { |name| puts name.to_proc } # error: 7003 Method `to_proc` does not exist on `String`
# `values_at` is the one of Hash: it does not find a header by Symbol (it returns [nil])
puts response.headers.values_at(:content_type) # error: 7002 Expected `String` but found `Symbol(:content_type)`
# The env of a response is an Env, not a Hash of symbols
puts response.env.nope # error: 7003 Method `nope` does not exist on `Faraday::Env`
