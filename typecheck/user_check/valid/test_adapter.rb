# typed: true
# frozen_string_literal: true

# docs/adapters/test-adapter.md: stubbed requests, as in the specs of an application

require 'faraday'

conn = Faraday.new do |builder|
  builder.adapter :test do |stub|
    stub.get('/ebi') do |_env|
      [200, { 'Content-Type': 'text/plain' }, 'shrimp']
    end

    # test exceptions too
    stub.get('/boom') do
      raise Faraday::ConnectionFailed
    end
  end
end
puts conn.get('/ebi').body

# Stubs outside of the adapter block
stubs = Faraday::Adapter::Test::Stubs.new do |stub|
  stub.get('/tamago') { |_env| [200, {}, 'egg'] }
end

conn = Faraday.new do |builder|
  builder.adapter :test, stubs do |stub|
    stub.get('/ebi') { |_env| [200, {}, 'shrimp'] }
  end
end

# Stub more requests after the connection exists, then check them
stubs.get('/uni') { |_env| [200, {}, 'urchin'] }
stubs.post('/ikura', 'roe') { [201, {}, 'created'] }
stubs.get('/sake') { |env| [200, { 'X-Path' => env.url.path }, 'salmon'] }
puts conn.get('/uni').body
stubs.verify_stubbed_calls
stubs.strict_mode = true
stubs.delete('/ikura') { [204, {}, ''] }
