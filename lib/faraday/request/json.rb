# typed: strict
# frozen_string_literal: true

require 'json'

module Faraday
  class Request
    # Request middleware that encodes the body as JSON.
    #
    # Processes only requests with matching Content-type or those without a type.
    # If a request doesn't have a type but has a body, it sets the Content-type
    # to JSON MIME-type.
    #
    # Doesn't try to encode bodies that already are in string form.
    class Json < Middleware
      MIME_TYPE = 'application/json'
      MIME_TYPE_REGEX = %r{^application/(vnd\..+\+)?json$}i

      #: (Faraday::Env env) -> void
      def on_request(env)
        match_content_type(env) do |data|
          env[:body] = encode(data)
        end
      end

      private

      #: (untyped data) -> untyped
      def encode(data)
        if options[:encoder].is_a?(Array) && options[:encoder].size >= 2
          options[:encoder][0].public_send(options[:encoder][1], data)
        elsif options[:encoder].respond_to?(:dump)
          options[:encoder].dump(data)
        else
          ::JSON.generate(data)
        end
      end

      # @yield the body of the request, unless it is a String
      #: (Faraday::Env env) { (untyped body) -> void } -> void
      def match_content_type(env, &block)
        return unless process_request?(env)

        env[:request_headers][CONTENT_TYPE] ||= MIME_TYPE
        yield env[:body] unless env[:body].respond_to?(:to_str)
      end

      #: (Faraday::Env env) -> bool
      def process_request?(env)
        type = request_type(env)
        body?(env) && (type.empty? || type.match?(MIME_TYPE_REGEX))
      end

      #: (Faraday::Env env) -> bool
      def body?(env)
        body = env[:body]
        case body
        when true, false
          true
        when nil
          # NOTE: nil can be converted to `"null"`, but this middleware doesn't process `nil` for the compatibility.
          false
        else
          !(body.respond_to?(:to_str) && body.empty?)
        end
      end

      #: (Faraday::Env env) -> String
      def request_type(env)
        raw_type = env[:request_headers][CONTENT_TYPE]
        return '' unless raw_type

        type = raw_type.to_s
        if (semi = type.index(';'))
          type = type.slice(0, semi) || ''
        end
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

Faraday::Request.register_middleware(json: Faraday::Request::Json)
