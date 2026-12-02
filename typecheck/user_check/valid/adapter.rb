# typed: true
# frozen_string_literal: true

# docs/adapters/custom/index.md: an adapter of your own

require 'faraday'

# The client of the fictional backend
class FlorpClient
  def initialize(pool_size:)
    @pool_size = pool_size
  end

  attr_accessor :some_fancy_florp_http_property

  Reply = Struct.new(:status, :headers, :body)

  def perform(method, url)
    Reply.new(200, { 'Content-Type' => 'text/plain' }, "#{method} #{url} (pool of #{@pool_size})")
  end
end

module Faraday
  class Adapter
    # An adapter for a fictional backend
    class FlorpHttp < Faraday::Adapter
      def call(env)
        super
        connection(env) do |conn|
          reply = conn.perform(env.method, env.url.to_s)
          save_response(env, reply.status, reply.body, reply.headers, 'OK')
        end
        @app.call(env)
      end

      def build_connection(_env)
        client = FlorpClient.new(pool_size: @connection_options[:pool_size] || 10)
        @config_block&.call(client)
        client
      end
    end
  end
end

Faraday::Adapter.register_middleware(florp_http: Faraday::Adapter::FlorpHttp)
