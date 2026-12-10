# typed: true
# frozen_string_literal: true

# docs/customization/custom-options.md: an options class of your own

require 'faraday'

# Options of a cache middleware
class CacheOptions < Faraday::BaseOptions
  MEMBERS = %i[ttl store].freeze

  attr_accessor :ttl, :store
end

# Options of a client library
class MyOptions < Faraday::BaseOptions
  MEMBERS = %i[timeout cache headers].freeze
  COERCIONS = { cache: CacheOptions }.freeze

  attr_accessor :timeout, :cache, :headers
end

options = MyOptions.new(timeout: 5, cache: { ttl: 60 })
puts options.cache.class
puts options.merge(cache: { store: :memory }).to_hash
options.merge!(timeout: nil, 'cache' => { 'ttl' => 30 })
puts options.to_hash.fetch(:timeout)
copy = MyOptions.from(options)
puts copy.timeout
puts copy.deep_dup.inspect
