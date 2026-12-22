# typed: true
# frozen_string_literal: true

require 'faraday'

# The helpers of Faraday::Utils are typed
puts Faraday::Utils.escape('a b').nope # error: 7003 Method `nope` does not exist on `String`
puts Faraday::Utils.parse_query(:a) # error: 7002 Expected `T.nilable(String)` but found `Symbol(:a)`
puts Faraday::Utils.basic_header_from('user') # error: 7004 Not enough arguments provided
puts Faraday::FlatParamsEncoder.escape('a b').nope # error: 7003 Method `nope` does not exist on `String`

# So are the methods of a connection that pass on to its middleware stack and its URL
conn = Faraday.new(url: 'http://httpbingo.org')
conn.request 'json' # error: 7002 Expected `Symbol` but found `String("json")`
puts conn.adapter&.nope # error: 7003 Method `nope` does not exist on `Faraday::RackBuilder::Handler`
puts conn.host.upcase # error: 7003 Method `upcase` does not exist on `NilClass`
conn.port = :http # error: 7002 Assigning a value to `port` that does not match expected type
puts conn.get('/users')['Content-Type', 'Accept'] # error: 7004 Too many arguments provided

# The other names of a method are typed like the method
headers = Faraday::Utils::Headers.new
headers.store('Accept') # error: 7004 Not enough arguments provided
puts headers.key?('Accept', 'Content-Type') # error: 7004 Too many arguments provided
puts headers.get_all # error: 7004 Not enough arguments provided
proxy = Faraday::ProxyOptions.from('http://proxy.example.org')
puts proxy.host.upcase # error: 7003 Method `upcase` does not exist on `NilClass`
