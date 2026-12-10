# typed: strict
# frozen_string_literal: true

module Faraday
  class Request
    # Middleware for supporting urlencoded requests.
    class UrlEncoded < Faraday::Middleware
      unless defined?(::Faraday::Request::UrlEncoded::CONTENT_TYPE)
        CONTENT_TYPE = 'Content-Type'
      end

      class << self
        #: String
        attr_accessor :mime_type
      end
      @mime_type = 'application/x-www-form-urlencoded' #: String

      # Encodes as "application/x-www-form-urlencoded" if not already encoded or
      # of another type.
      #
      # @param env [Faraday::Env]
      #: (Faraday::Env env) -> Faraday::Response
      def call(env)
        match_content_type(env) do |data|
          params = Faraday::Utils::ParamsHash[data]
          env.body = params.to_query(env.params_encoder)
        end
        @app.call env
      end

      # @param env [Faraday::Env]
      # @yield [request_body] Body of the request
      #: (Faraday::Env env) { (untyped request_body) -> void } -> void
      def match_content_type(env, &block)
        return unless process_request?(env)

        env.request_headers[CONTENT_TYPE] ||= self.class.mime_type
        return if env.body.respond_to?(:to_str) || env.body.respond_to?(:read)

        yield(env.body)
      end

      # @param env [Faraday::Env]
      #
      # @return [Boolean, nil] True if the request has a body and its Content-Type is
      #                   urlencoded or not set, +false+ if the Content-Type is another one,
      #                   +nil+ or +false+ if it has no body.
      #: (Faraday::Env env) -> bool?
      def process_request?(env)
        type = request_type(env)
        env.body && (type.empty? || (type.valid_encoding? && type.casecmp?(self.class.mime_type)))
      end

      # @param env [Faraday::Env]
      #
      # @return [String]
      #: (Faraday::Env env) -> String
      def request_type(env)
        type = env.request_headers[CONTENT_TYPE].to_s
        type = type.split(';', 2).first if type.index(';')
        # Only strip real OWS: leave blank or malformed values as they are.
        if type.valid_encoding? && (type.start_with?(' ', "\t") || type.end_with?(' ', "\t"))
          stripped = type.strip
          type = stripped unless stripped.empty?
        end
        type
      end
    end
  end
end

Faraday::Request.register_middleware(url_encoded: Faraday::Request::UrlEncoded)
