# typed: true
# frozen_string_literal: true

# This file stays at +typed: true+. +Logger+ reads +@options+, which +Middleware+ sets in its
# +initialize+ without declaring it (error 6002 in strict mode). A file cannot declare an
# instance variable of its parent, and reading it through +options+ would change the code (a
# subclass may override the reader). Raise it once +Middleware+ declares +@options+.

require 'forwardable'
require 'logger'
require 'faraday/logging/formatter'

module Faraday
  class Response
    # Logger is a middleware that logs internal events in the HTTP request
    # lifecycle to a given Logger object. By default, this logs to STDOUT. See
    # Faraday::Logging::Formatter to see specifically what is logged.
    class Logger < Middleware
      DEFAULT_OPTIONS = { formatter: Logging::Formatter }.merge(Logging::Formatter::DEFAULT_OPTIONS).freeze #: Hash[Symbol, untyped]

      # @param app [#call]
      # @param logger [#debug, #info, #warn, #error, #fatal, nil] the logger, +::Logger.new($stdout)+ by default
      # @param options [Hash] options of the middleware and of the formatter, see {Logging::Formatter}
      #   (+:formatter+ is the formatter class)
      # @yield [formatter] to configure the formatter
      #: (untyped app, ?untyped logger, ?Hash[Symbol, untyped] options) ?{ (untyped formatter) -> void } -> void
      def initialize(app, logger = nil, options = {}, &block)
        super(app, options)
        logger ||= ::Logger.new($stdout)
        formatter_class = @options.delete(:formatter)
        @formatter = formatter_class.new(logger: logger, options: @options)
        yield @formatter if block_given?
      end

      # @param env [Faraday::Env]
      #: (Faraday::Env env) -> Faraday::Response
      def call(env)
        @formatter.request(env)
        super
      end

      # @param env [Faraday::Env]
      #: (Faraday::Env env) -> void
      def on_complete(env)
        @formatter.response(env)
      end

      # @param exc [StandardError]
      #: (StandardError exc) -> void
      def on_error(exc)
        @formatter.exception(exc) if @formatter.respond_to?(:exception)
      end
    end
  end
end

Faraday::Response.register_middleware(logger: Faraday::Response::Logger)
