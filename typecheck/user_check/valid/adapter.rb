# typed: true
# frozen_string_literal: true

# docs/adapters/custom/index.md: an adapter of your own

require 'faraday'

module Faraday
  class Adapter
    # An adapter for a fictional backend
    class FlorpHttp < Faraday::Adapter
      def call(env)
        super
        connection(env) do |conn|
          puts conn
        end
        save_response(env, 200, 'body', { 'Content-Type' => 'text/plain' }, 'OK')
        @app.call(env)
      end

      def build_connection(_env)
        @config_block&.call(Object.new)
        Object.new
      end
    end
  end
end

Faraday::Adapter.register_middleware(florp_http: Faraday::Adapter::FlorpHttp)
