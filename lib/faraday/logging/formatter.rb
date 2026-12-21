# typed: strict
# frozen_string_literal: true

require 'pp' # This require is necessary for Hash#pretty_inspect to work, do not remove it, people rely on it.

module Faraday
  module Logging
    # Serves as an integration point to customize logging
    class Formatter
      extend Forwardable

      DEFAULT_OPTIONS = { headers: true, bodies: false, errors: false,
                          log_level: :info }.freeze #: Hash[Symbol, untyped]

      # @param logger [#debug, #info, #warn, #error, #fatal] the logger, usually a +::Logger+
      # @param options [Hash] +:headers+ and +:bodies+ (a boolean, or a Hash with the
      #   keys +:request+ and +:response+), +:errors+ (a boolean) and +:log_level+
      #   (+:debug+, +:info+, +:warn+, +:error+ or +:fatal+)
      #: (logger: untyped, options: Hash[Symbol, untyped]) -> void
      def initialize(logger:, options:)
        @logger = logger
        @options = DEFAULT_OPTIONS.merge(options) #: Hash[Symbol, untyped]
        unless %i[debug info warn error fatal].include?(@options[:log_level])
          @options[:log_level] = :info
        end
        # The replacement is a String or a Hash, but Sorbet types +String#gsub+ as one or the other.
        @filter = [] #: Array[[String | Regexp, untyped]]
      end

      # Forwardable makes these methods, so they cannot have a comment signature: users get
      # the signatures of rbi/faraday.rbi.
      def_delegators :@logger, :debug, :info, :warn, :error, :fatal

      # @param env [Faraday::Env]
      #: (Faraday::Env env) -> void
      def request(env)
        public_send(log_level) do
          "request: #{env.method.upcase} #{apply_filters(env.url.to_s)}"
        end

        log_headers('request', env.request_headers) if log_headers?(:request)
        log_body('request', env[:body]) if env[:body] && log_body?(:request)
      end

      # @param env [Faraday::Env]
      #: (Faraday::Env env) -> void
      def response(env)
        public_send(log_level) { "response: Status #{env.status}" }

        log_headers('response', env.response_headers) if log_headers?(:response)
        log_body('response', env[:body]) if env[:body] && log_body?(:response)
      end

      # @param exc [Exception]
      #: (Exception exc) -> void
      def exception(exc)
        return unless log_errors?

        public_send(log_level) { "error: #{apply_filters(exc.full_message)}" }

        # Untyped: Sorbet does not narrow the type with +respond_to?+, and only Faraday::Error
        # and some other errors have +response_headers+ and +response_body+.
        # @type var with_response: untyped
        with_response = exc #: as untyped
        if with_response.respond_to?(:response_headers) && log_headers?(:error)
          log_headers('error', with_response.response_headers)
        end
        return unless with_response.respond_to?(:response_body) && with_response.response_body && log_body?(:error)

        log_body('error', with_response.response_body)
      end

      # Replaces what matches +filter_word+ in the logged URLs, headers, bodies and errors.
      #
      # @param filter_word [String, Regexp] the pattern to replace
      # @param filter_replacement [String, Hash] the replacement, as in +String#gsub+
      #: (String | Regexp filter_word, String | Hash[untyped, untyped] filter_replacement) -> void
      def filter(filter_word, filter_replacement)
        @filter.push([filter_word, filter_replacement])
      end

      private

      #: (Hash[untyped, untyped]? headers) -> String?
      def dump_headers(headers)
        return if headers.nil?

        headers.map { |k, v| "#{k}: #{v.inspect}" }.join("\n")
      end

      #: (untyped body) -> String
      def dump_body(body)
        if body.respond_to?(:to_str)
          body.to_str.encode(::Encoding::UTF_8, undef: :replace, invalid: :replace)
        else
          pretty_inspect(body)
        end
      end

      #: (untyped body) -> String
      def pretty_inspect(body)
        body.pretty_inspect
      end

      #: (Symbol type) -> untyped
      def log_headers?(type)
        case @options[:headers]
        when Hash
          @options[:headers][type]
        else
          @options[:headers]
        end
      end

      #: (Symbol type) -> untyped
      def log_body?(type)
        case @options[:bodies]
        when Hash
          @options[:bodies][type]
        else
          @options[:bodies]
        end
      end

      #: () -> untyped
      def log_errors?
        @options[:errors]
      end

      #: (String? output) -> String?
      def apply_filters(output)
        @filter.each do |pattern, replacement|
          output = output.to_s.gsub(pattern, replacement)
        end
        output
      end

      #: () -> Symbol
      def log_level
        @options[:log_level]
      end

      #: (String type, Hash[untyped, untyped]? headers) -> void
      def log_headers(type, headers)
        public_send(log_level) { "#{type}: #{apply_filters(dump_headers(headers))}" }
      end

      #: (String type, untyped body) -> void
      def log_body(type, body)
        public_send(log_level) { "#{type}: #{apply_filters(dump_body(body))}" }
      end
    end
  end
end
