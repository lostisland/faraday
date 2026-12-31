# Parallel Requests

Some adapters support running requests in parallel.
This can be achieved using the `#in_parallel` method on the connection object.

```ruby
# Install the Typhoeus adapter with `gem install faraday-typhoeus` first.
require 'faraday/typhoeus'

conn = Faraday.new('http://httpbingo.org') do |faraday|
  faraday.adapter :typhoeus
end

now = Time.now

conn.in_parallel do
  conn.get('/delay/3')
  conn.get('/delay/3')
end

# This should take about 3 seconds, not 6.
puts "Time taken: #{Time.now - now}"
```

## Sharing a Typhoeus queue across connections

If two services need different connection settings, give each its own Typhoeus
connection and pass the same `Typhoeus::Hydra` to both `in_parallel` blocks.
Queue both requests inside the inner block. Leaving that block runs the shared
queue, so two consecutive blocks would run the requests one after the other.

```ruby
require 'faraday/typhoeus'

orders = Faraday.new('https://orders.example.com', request: { timeout: 5 }) do |f|
  f.adapter :typhoeus
end
users = Faraday.new('https://users.example.com', request: { timeout: 2 }) do |f|
  f.adapter :typhoeus
end

hydra = Typhoeus::Hydra.new
responses = []
orders.in_parallel(hydra) do
  users.in_parallel(hydra) do
    responses << orders.get('/orders')
    responses << users.get('/users')
  end
end

responses.each { |response| puts response.status }
```

## A note on Async

You might have heard about [Async] and its native integration with Ruby 3.0.
The good news is that you can already use Async with Faraday (thanks to the [async-http-faraday] gem)
and this does not require the use of `#in_parallel` to run parallel requests.
Instead, you only need to wrap your Faraday code into an Async block:

```ruby
# Install the Async adapter with `gem install async-http-faraday` first.
require 'async/http/faraday'

conn = Faraday.new('http://httpbingo.org') do |faraday|
  faraday.adapter :async_http
end

now = Time.now

# NOTE: This is not limited to a single connection anymore!
# You can run parallel requests spanning multiple connections.
Async do
  Async { conn.get('/delay/3') }
  Async { conn.get('/delay/3') }
end

# This should take about 3 seconds, not 6.
puts "Time taken: #{Time.now - now}"

```

With Async, a single `Async` block can span multiple connections without
passing a parallel manager to each one.

[Async]: https://github.com/socketry/async
[async-http-faraday]: https://github.com/socketry/async-http-faraday
