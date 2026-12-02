# typed: true
# frozen_string_literal: true

require 'faraday'

# The URL of a connection is a String or a URI, not a number
Faraday.new(42) # error: 7002 for argument `url`

# A block that configures the connection gets a Connection
Faraday.new { |connection| connection.nope(1) } # error: 7003 Method `nope` does not exist on `Faraday::Connection`

# The adapter is a Symbol or a Class
Faraday.default_adapter = 'net_http' # error: 7002 Assigning a value to `adapter`

conn = Faraday.new(url: 'http://httpbingo.org')

# A path is a String or a URI
conn.get(42) # error: 7002 for argument `url`
# Query parameters are a Hash
conn.get('/search', 'page=1') # error: 7002 for argument `params`
# Headers are a Hash
conn.post('/users', '{}', 'Accept: application/json') # error: 7002 for argument `headers`
# The top level methods are checked too
Faraday.get(:path) # error: 7002 for argument `url`

# A request has `headers`, not `header`
conn.get('/users') { |req| req.header['Accept'] = 'text/plain' } # error: 7003 Method `header` does not exist on `Faraday::Request`

# A timeout is a number
conn.get('/slow') { |req| req.options.timeout = 'slow' } # error: 7002 Assigning a value to `timeout`

# A request has a proxy only when the connection has one
conn.get('/users') { |req| req.options.proxy.update(uri: 'http://p.test') } # error: 7003 Method `update` does not exist
