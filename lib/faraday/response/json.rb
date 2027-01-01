# typed: strict
# frozen_string_literal: true

require 'json'

module Faraday
  class Response
    # Parse response bodies as JSON.
    class Json < Middleware
      # UTF-8 byte order mark, which some servers put in front of a JSON document
      BOM = "\xEF\xBB\xBF".b.freeze #: String

      # @param app [#call, nil]
      # @param parser_options options for the parser, and +:decoder+ to
      #   choose another one (a module that implements +load+, or a module and method name pair)
      # @param content_type the content types to
      #   parse, any content type when empty or +nil+
      # @param preserve_raw keep the original body in +env[:raw_body]+
      #: (
      #|   ?untyped app,
      #|   ?parser_options: Hash[Symbol, untyped]?,
      #|   ?content_type: (String | Regexp | Array[String | Regexp])?,
      #|   ?preserve_raw: bool
      #| ) -> void
      def initialize(app = nil, parser_options: nil, content_type: /\bjson$/i, preserve_raw: false)
        super(app)
        @parser_options = parser_options&.dup #: Hash[Symbol, untyped]?
        @content_types = Array(content_type) #: Array[String | Regexp]
        @preserve_raw = preserve_raw

        process_parser_options
      end

      #: (Faraday::Env env) -> void
      def on_complete(env)
        process_response(env) if parse_response?(env)
      end

      private

      #: (Faraday::Env env) -> void
      def process_response(env)
        env[:raw_body] = env[:body] if @preserve_raw
        env[:body] = parse(env[:body])
      rescue StandardError, SyntaxError => e
        raise Faraday::ParsingError.new(e, env[:response])
      end

      #: (untyped body) -> untyped
      def parse(body)
        body = skip_bom(body)
        return if body.strip.empty?

        decoder, method_name = @decoder_options

        decoder.public_send(method_name, body, **(@parser_options || {}))
      end

      # RFC 8259 lets a parser ignore a byte order mark, the ones in the standard library don't.
      #: (untyped body) -> untyped
      def skip_bom(body)
        body = body.to_str
        # Look at the first byte before slicing, to not allocate for other bodies
        return body unless body.getbyte(0) == BOM.getbyte(0) && body.byteslice(0, 3).to_s.b == BOM

        body.byteslice(3, body.bytesize - 3)
      end

      #: (Faraday::Env env) -> bool
      def parse_response?(env)
        process_response_type?(env) &&
          env[:body].respond_to?(:to_str)
      end

      #: (Faraday::Env env) -> bool
      def process_response_type?(env)
        type = response_type(env)
        @content_types.empty? || @content_types.any? do |pattern|
          pattern.is_a?(Regexp) ? type.match?(pattern) : (type.valid_encoding? && type.casecmp?(pattern))
        end
      end

      #: (Faraday::Env env) -> String
      def response_type(env)
        type = env[:response_headers][CONTENT_TYPE].to_s
        type = type.split(';', 2).first if type.index(';')
        # Only strip real OWS: leave blank or malformed values as they are.
        if type.valid_encoding? && (type.start_with?(' ', "\t") || type.end_with?(' ', "\t"))
          stripped = type.strip
          type = stripped unless stripped.empty?
        end
        type
      end

      #: () -> void
      def process_parser_options
        @decoder_options = @parser_options&.delete(:decoder) #: untyped

        @decoder_options =
          if @decoder_options.is_a?(Array) && @decoder_options.size >= 2
            @decoder_options.slice(0, 2)
          elsif @decoder_options&.respond_to?(:load) # rubocop:disable Lint/RedundantSafeNavigation
            # In some versions of Rails, `nil` responds to `load` - hence the safe navigation check above
            [@decoder_options, :load]
          else
            [::JSON, :parse]
          end
      end
    end
  end
end

Faraday::Response.register_middleware(json: Faraday::Response::Json)
