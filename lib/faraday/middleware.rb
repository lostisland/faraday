# typed: strict
# frozen_string_literal: true

require 'monitor'

module Faraday
  # Middleware is the basic base class of any Faraday middleware.
  class Middleware
    extend MiddlewareRegistry
    include App

    # The next application in the stack: it takes an {Env} and returns a {Response}.
    #
    # The signature says {App}, so that +app.call(env)+ is checked. At runtime it is
    # whatever the middleware was built with, which only has to respond to +call+.
    #
    # @return [Faraday::App]
    #: App & Object
    attr_reader :app

    # The options of this middleware: its +DEFAULT_OPTIONS+ merged with the options it was built with,
    # usually a Hash. It is untyped, because a subclass can store anything in +@options+ (an options
    # object built with +RetryOptions.from(options)+, for example) and read it through this reader.
    #: untyped
    attr_reader :options

    # The default options of a middleware: none. A subclass defines its own.
    DEFAULT_OPTIONS = {}.freeze #: Hash[Symbol, untyped]
    # Guards the writes of the default options of the middleware classes.
    LOCK = Mutex.new

    # @param app [#call, nil] the next application in the stack
    # @param options [Hash] options, usually with Symbol keys, merged over the +DEFAULT_OPTIONS+ of
    #   the class. It cannot be +nil+.
    #: (?untyped app, ?Hash[untyped, untyped] options) -> void
    def initialize(app = nil, options = {})
      @app = app
      @options = self.class.default_options.merge(options) #: untyped
    end

    class << self
      # Faraday::Middleware::default_options= allows user to set default options at the Faraday::Middleware
      # class level.
      #
      # @example Set the Faraday::Response::RaiseError option, `include_request` to `false`
      # my_app/config/initializers/my_faraday_middleware.rb
      #
      # Faraday::Response::RaiseError.default_options = { include_request: false }
      #
      #: (?Hash[Symbol, untyped] options) -> void
      def default_options=(options = {})
        validate_default_options(options)
        LOCK.synchronize do
          @default_options = default_options.merge(options)
        end
      end

      # default_options attr_reader that initializes class instance variable
      # with the values of any Faraday::Middleware defaults, and merges with
      # subclass defaults
      #: -> Hash[Symbol, untyped]
      def default_options # steep:ignore MethodBodyTypeMismatch
        @default_options ||= DEFAULT_OPTIONS.merge(default_options_constant) #: Hash[Symbol, untyped]?
      end

      private

      # The +DEFAULT_OPTIONS+ constant of this class, looked up on each call, so
      # that a subclass can define its own. It replaces +self::DEFAULT_OPTIONS+,
      # which Sorbet rejects as a dynamic constant reference.
      #: -> Hash[Symbol, untyped]
      def default_options_constant
        const_get(:DEFAULT_OPTIONS)
      end

      #: (Hash[Symbol, untyped] options) -> void
      def validate_default_options(options)
        invalid_keys = options.keys.reject { |opt| default_options_constant.key?(opt) }
        return unless invalid_keys.any?

        raise(Faraday::InitializationError,
              "Invalid options provided. Keys not found in #{self}::DEFAULT_OPTIONS: #{invalid_keys.join(', ')}")
      end
    end

    # Runs the request through the +on_request+ hook, the next application and the
    # +on_complete+ hook, and the +on_error+ hook if that raises. Each hook is
    # optional: it is only called when the subclass defines it.
    #
    # @param env [Faraday::Env] the environment of the request
    # @return [Faraday::Response] the response of the next application
    #: (Env env) -> Response
    def call(env)
      # Sorbet cannot see on_request, on_complete and on_error, which only exist in subclasses.
      # @type var hooks: untyped
      hooks = self #: as untyped
      hooks.on_request(env) if respond_to?(:on_request)
      app.call(env).on_complete do |environment|
        hooks.on_complete(environment) if respond_to?(:on_complete)
      end
    rescue StandardError => e
      hooks.on_error(e) if respond_to?(:on_error)
      raise
    end

    # Closes the next application, or warns when it cannot be closed.
    #: -> void
    def close
      # Untyped: +close+ is not part of {App}.
      next_app = app #: untyped
      if next_app.respond_to?(:close)
        next_app.close
      else
        warn "#{app} does not implement #close!"
      end
    end
  end
end
