# typed: strict
# frozen_string_literal: true

module Faraday
  # Base class for all Faraday adapters. Adapters are
  # responsible for fulfilling a Faraday request.
  class Adapter
    extend MiddlewareRegistry
    include App

    CONTENT_LENGTH = 'Content-Length'

    TIMEOUT_KEYS = {
      read: :read_timeout,
      open: :open_timeout,
      write: :write_timeout
    }.freeze #: Hash[Symbol, Symbol]

    # This module marks an Adapter as supporting parallel requests.
    module Parallelism
      # @param value [Boolean] whether the adapter supports parallel requests
      #: (bool value) -> void
      def supports_parallel=(value)
        @supports_parallel = value #: bool?
      end

      # @return [Boolean] whether the adapter supports parallel requests
      #: -> bool
      def supports_parallel?
        # Sorbet only takes a nilable declaration outside of +initialize+, so it sees +nil+ here.
        # +Adapter+ sets a Boolean with +supports_parallel=+ and +inherited+ copies it to each
        # subclass. A class that only extends this module and never sets it gets +nil+, as before.
        @supports_parallel #: as bool
      end

      # Gives a subclass the same +supports_parallel+ value as its parent.
      #
      # @param subclass [Class] the new subclass of the adapter
      #: (singleton(Adapter) subclass) -> void
      def inherited(subclass)
        super
        subclass.supports_parallel = supports_parallel?
      end
    end

    extend Parallelism

    self.supports_parallel = false

    # @param _app [Object, nil] unused, the adapter is the last application in the stack
    # @param opts [Hash{Symbol => Object}] the connection options, stored in +@connection_options+
    # @yield [client] the configuration block, stored in +@config_block+. It is up to the adapter
    #   to call it, with the HTTP client it builds.
    #: (?untyped _app, ?Hash[Symbol, untyped] opts) ?{ (untyped client) -> void } -> void
    def initialize(_app = nil, opts = {}, &block)
      # steep:ignore:start
      @app = lambda(&:response) #: untyped
      # steep:ignore:end
      @connection_options = opts
      @config_block = block
    end

    # Yields or returns an adapter's configured connection. Depends on
    # #build_connection being defined on this adapter.
    #
    # @param env [Faraday::Env, Hash] The env object for a faraday request.
    #
    # @yield [conn] the HTTP connection object
    # @return The return value of the given block, or the HTTP connection object
    #         if no block is given. It is untyped, because the adapter defines both.
    #: ((Env | Hash[Symbol, untyped]) env) ?{ (untyped conn) -> untyped } -> untyped
    def connection(env, &block)
      # #build_connection is defined by each adapter, not by Faraday::Adapter, so Sorbet cannot see
      # it and rejects a call to it. +__send__+ is not checked, reaches a private method like the
      # call it replaces, and does not call a +send+ method that the adapter defines.
      conn = __send__(:build_connection, env)
      return conn unless block_given?

      yield conn
    end

    # Close any persistent connections. The adapter should still be usable
    # after calling close.
    #: -> void
    def close
      # Possible implementation:
      #   @app.close if @app.respond_to?(:close)
    end

    # Prepares the response of the request. Adapters extend it, and call +super+ first.
    #
    # @param env [Faraday::Env] the environment of the request
    # @return [Faraday::Response] the new, unfinished response
    #: (Env env) -> Response
    def call(env)
      env.clear_body if env.needs_body?
      env.response = Response.new
    end

    private

    # @param env [Faraday::Env] the environment of the request
    # @param status [Integer, nil] the HTTP status
    # @param body [Object, nil] the response body, usually a String. It is untyped, because the
    #   test adapter stores whatever a stub returns.
    # @param headers [#each, nil] the response headers, as a Hash or any object that yields pairs
    # @param reason_phrase [#to_s, nil] the HTTP reason phrase
    # @param finished [Boolean] whether to finish the response, which runs the +on_complete+ callbacks
    # @return [Faraday::Response] the response of the request
    # @yield [response_headers] to add to the response headers
    # @yieldparam response_headers [Faraday::Utils::Headers]
    #: (Env env, Integer? status, untyped body, ?untyped headers, ?Object? reason_phrase, ?finished: bool) ?{ (Utils::Headers response_headers) -> void } -> Response
    def save_response(env, status, body, headers = nil, reason_phrase = nil, # steep:ignore MethodBodyTypeMismatch
                      finished: true, &block)
      env.status = status
      env.body = body
      env.reason_phrase = reason_phrase&.to_s&.strip
      env.response_headers = Utils::Headers.new.tap do |response_headers|
        response_headers.update headers unless headers.nil?
        yield(response_headers) if block_given?
      end

      unless env.parallel? || !finished
        # Faraday::Adapter#call sets the response, so it is there. A nil still raises NoMethodError.
        # @type var response: Response
        response = env.response #: as !nil
        response.finish(env)
      end
      env.response #: as !nil
    end

    # Fetches either a read, write, or open timeout setting. Defaults to the
    # :timeout value if a more specific one is not given.
    #
    # @param type [Symbol] Describes which timeout setting to get: :read,
    #                      :write, or :open.
    # @param options [Hash, Faraday::RequestOptions] Hash containing Symbol keys like :timeout,
    #                       :read_timeout, :write_timeout, or :open_timeout. Anything that
    #                       responds to +[]+ with a Symbol works, like the request options.
    #
    # @return [Object, nil] Timeout duration in seconds, or nil if no timeout
    #                       has been set. It is untyped, because it is whatever
    #                       the options hold (an Integer, a Float, an ActiveSupport::Duration, ...).
    #: (Symbol type, untyped options) -> untyped
    def request_timeout(type, options)
      key = TIMEOUT_KEYS.fetch(type) do
        msg = "Expected :read, :write, :open. Got #{type.inspect} :("
        raise ArgumentError, msg
      end
      options[key] || options[:timeout]
    end
  end
end

require 'faraday/adapter/test'
