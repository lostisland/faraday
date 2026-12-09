# typed: true
# frozen_string_literal: true

require 'faraday/adapter_registry'

module Faraday
  # A Builder that processes requests into responses by passing through an inner
  # middleware stack (heavily inspired by Rack).
  #
  # @example
  #   Faraday::Connection.new(url: 'http://httpbingo.org') do |builder|
  #     builder.request  :url_encoded  # Faraday::Request::UrlEncoded
  #     builder.adapter  :net_http     # Faraday::Adapter::NetHttp
  #   end
  class RackBuilder
    # Used to detect missing arguments
    # It is untyped, because it is the default of the +klass+ parameter of {#adapter}, which is not an Object.
    NO_ARGUMENT = Object.new #: untyped

    # The message of the error raised when the stack is modified after a request was made.
    LOCK_ERR = "can't modify middleware stack after making a request"
    MISSING_ADAPTER_ERROR = "An attempt to run a request with a Faraday::Connection without adapter has been made.\n" \
                            "Please set Faraday.default_adapter or provide one when initializing the connection.\n" \
                            'For more info, check https://lostisland.github.io/faraday/usage/.'

    # The handlers of the middleware stack, from the outermost to the innermost.
    # They do not include the adapter, see {#adapter}.
    #: Array[Handler]
    attr_accessor :handlers

    # Error raised when trying to modify the stack after calling `lock!`
    class StackLocked < RuntimeError; end

    # borrowed from ActiveSupport::Dependencies::Reference &
    # ActionDispatch::MiddlewareStack::Middleware
    class Handler
      REGISTRY = Faraday::AdapterRegistry.new

      # @return [String] the name of the middleware class
      #: String
      attr_reader :name

      # @param klass [Module, String] the middleware class, or its name, which {#klass} resolves
      # @param args [Array<Object>] the arguments for +klass.new+, after the app
      # @param kwargs [Hash{Symbol => Object}] the keyword arguments for +klass.new+
      # @yield the block for +klass.new+, whatever it expects
      #: ((Module | String) klass, *untyped args, **untyped kwargs) ?{ (untyped) -> untyped } -> void
      def initialize(klass, *args, **kwargs, &block)
        @name = klass.to_s
        REGISTRY.set(klass) if klass.respond_to?(:name)
        @args = args
        @kwargs = kwargs
        @block = block
      end

      # @return [Object] the middleware class. It is untyped, because Sorbet only knows that a class
      #   is a +Module+, which has no +new+, and the class is looked up by name.
      #: -> untyped
      def klass
        REGISTRY.get(@name)
      end

      #: -> String
      def inspect
        @name
      end

      # @param other [Handler, Module, #to_s] a Handler, which is equal when it has the same name,
      #   a class, which is equal when it is the class of this Handler, or anything else, which is
      #   equal when its +to_s+ is the name of this Handler
      #: (untyped other) -> bool
      def ==(other)
        if other.is_a? Handler
          name == other.name
        elsif other.respond_to? :name
          klass == other
        else
          @name == other.to_s
        end
      end

      # Builds the middleware or the adapter.
      #
      # @param app [#call, nil] the next application in the stack
      # @return [Faraday::App] the new middleware or adapter
      #: (?untyped app) -> (App & Object)
      def build(app = nil)
        klass.new(app, *@args, **@kwargs, &@block)
      end
    end

    # @yield [builder] to configure the stack, instead of the default one
    #: ?{ (RackBuilder builder) -> void } -> void
    def initialize(&block)
      @adapter = nil
      @handlers = []
      build(&block)
    end

    #: (RackBuilder original) -> void
    def initialize_dup(original)
      super
      @adapter = original.adapter
      @handlers = original.handlers.dup
      # @app is memoized on the first request. Drop it so the duplicate
      # rebuilds from the copied handlers and middleware added after dup runs.
      @app = nil
    end

    # @yield [builder] to configure the stack, instead of the default one
    #: ?{ (RackBuilder builder) -> void } -> void
    def build(&block)
      raise_if_locked
      block_given? ? yield(self) : request(:url_encoded)
      adapter(Faraday.default_adapter, **Faraday.default_adapter_options) unless @adapter
    end

    # @param idx [Integer] the position of the handler
    # @return [Handler, nil] the handler at +idx+, if there is one
    #: (Integer idx) -> Handler?
    def [](idx)
      @handlers[idx]
    end

    # Locks the middleware stack to ensure no further modifications are made.
    #: -> Array[Handler]
    def lock!
      @handlers.freeze
    end

    #: -> bool
    def locked?
      @handlers.frozen?
    end

    # The methods that take +...+ (+use+, +request+, +response+, +insert+, +insert_before+,
    # +insert_after+ and +swap+) have no comment signature, because Sorbet does not support
    # one for argument forwarding. Users get their signatures from rbi/faraday.rbi. They
    # forward their arguments to +klass.new+, see {Handler#initialize}: a class or a
    # registered Symbol, then its arguments and block.

    # Adds a middleware at the end of the stack, before the adapter. The arguments after
    # +klass+, and the block, are passed to +klass.new+ after the app.
    #
    # @param klass [Module, Symbol] the middleware class, or a Symbol registered
    #   with {Faraday::Middleware.register_middleware}
    # @raise [StackLocked] if the stack is locked
    # @raise [RuntimeError] if +klass+ is an adapter
    def use(klass, ...)
      if klass.is_a? Symbol
        untyped_self.__send__(:use_symbol, Faraday::Middleware, klass, ...)
      else
        raise_if_locked
        raise_if_adapter(klass)
        @handlers << handler_class.new(klass, ...)
      end
    end

    # Adds a request middleware at the end of the stack, before the adapter. The arguments
    # after +key+, and the block, are passed to the middleware class after the app.
    #
    # @param key [Symbol] a Symbol registered with
    #   {Faraday::MiddlewareRegistry#register_middleware Faraday::Request.register_middleware}
    def request(key, ...)
      untyped_self.__send__(:use_symbol, Faraday::Request, key, ...)
    end

    # Adds a response middleware at the end of the stack, before the adapter. The first argument
    # is a Symbol registered with +Faraday::Response.register_middleware+. The arguments after it,
    # and the block, are passed to the middleware class after the app.
    def response(...)
      untyped_self.__send__(:use_symbol, Faraday::Response, ...)
    end

    # Sets the adapter of the stack, or returns it when called without arguments.
    #
    # @param klass [Module, String, Symbol, nil] the adapter class, its name, or a Symbol registered
    #   with {Faraday::Adapter.register_middleware}. Without it, the current adapter is returned.
    # @param args [Array<Object>] the arguments for +klass.new+, after the app
    # @param kwargs [Hash{Symbol => Object}] the keyword arguments for +klass.new+
    # @yield the configuration block for +klass.new+, whatever the adapter expects
    # @return [Handler, nil] the adapter, if there is one
    # @raise [StackLocked] if the stack is locked
    #: (?(Module | String | Symbol)? klass, *untyped args, **untyped kwargs) ?{ (untyped) -> untyped } -> Handler?
    def adapter(klass = NO_ARGUMENT, *args, **kwargs, &block)
      return @adapter if klass == NO_ARGUMENT || klass.nil?

      raise_if_locked
      klass = Faraday::Adapter.lookup_middleware(klass) if klass.is_a?(Symbol)
      @adapter = handler_class.new(klass, *args, **kwargs, &block)
    end

    ## methods to push onto the various positions in the stack:

    # Inserts a middleware before another one. After +index+ come the middleware class (not a
    # Symbol), its arguments and its block, like in {#use}.
    #
    # @param index [Integer, Handler, Module, String, Symbol] the position, or the handler (or
    #   class, or name) of the middleware to insert it before
    # @raise [StackLocked] if the stack is locked
    def insert(index, ...)
      raise_if_locked
      index = assert_index(index)
      handler = handler_class.new(...)
      @handlers.insert(index, handler)
    end

    alias insert_before insert

    # Inserts a middleware after another one. After +index+ come the middleware class (not a
    # Symbol), its arguments and its block, like in {#use}.
    #
    # @param index [Integer, Handler, Module, String, Symbol] the position, or the handler (or
    #   class, or name) of the middleware to insert it after
    # @raise [StackLocked] if the stack is locked
    def insert_after(index, ...)
      index = assert_index(index)
      untyped_self.__send__(:insert, index + 1, ...)
    end

    # Replaces a middleware with another one. After +index+ come the new middleware class (not
    # a Symbol), its arguments and its block, like in {#use}.
    #
    # @param index [Integer, Handler, Module, String, Symbol] the position, or the handler (or
    #   class, or name) of the middleware to replace
    # @raise [StackLocked] if the stack is locked
    def swap(index, ...)
      raise_if_locked
      index = assert_index(index)
      @handlers.delete_at(index)
      untyped_self.__send__(:insert, index, ...)
    end

    # Removes a middleware from the stack.
    #
    # @param handler [Handler, Module, String, Symbol] the handler, or its class or name
    # @return [Handler, nil] the removed handler, if there was one
    # @raise [StackLocked] if the stack is locked
    #: ((Handler | Module | String | Symbol) handler) -> Handler?
    def delete(handler)
      raise_if_locked
      @handlers.delete(handler)
    end

    # Processes a Request into a Response by passing it through this Builder's
    # middleware stack.
    #
    # @param connection [Faraday::Connection]
    # @param request [Faraday::Request]
    #
    # @return [Faraday::Response]
    #: (Connection connection, Request request) -> Response
    def build_response(connection, request)
      app.call(build_env(connection, request))
    end

    # The "rack app" wrapped in middleware. All requests are sent here.
    #
    # The builder is responsible for creating the app object. After this,
    # the builder gets locked to ensure no further modifications are made
    # to the middleware stack.
    #
    # Returns an object that responds to `call` and returns a Response.
    #
    # @return [Faraday::App]
    #: -> (App & Object)
    def app
      @app ||= begin
        lock!
        ensure_adapter!
        to_app
      end
    end

    # @return [Faraday::App] the application
    #: -> (App & Object)
    def to_app
      # last added handler is the deepest and thus closest to the inner app
      # adapter is always the last one
      @handlers.reverse.inject(@adapter.build) do |app, handler|
        handler.build(app)
      end
    end

    #: (Object other) -> bool
    def ==(other)
      # Sorbet cannot tell that the comparisons of the untyped instance variables are Booleans.
      other.is_a?(self.class) && @handlers == other.handlers && @adapter == other.adapter #: as bool
    end

    # ENV Keys
    # :http_method - a symbolized request HTTP method (:get, :post)
    # :body   - the request body that will eventually be converted to a string.
    # :url    - URI instance for the current request.
    # :status           - HTTP response status code
    # :request_headers  - hash of HTTP Headers to be sent to the server
    # :response_headers - Hash of HTTP headers from the server
    # :parallel_manager - sent if the connection is in parallel mode
    # :request - Hash of options for configuring the request.
    #   :timeout      - open/read timeout Integer in seconds
    #   :open_timeout - read timeout Integer in seconds
    #   :proxy        - Hash of proxy options
    #     :uri        - Proxy Server URI
    #     :user       - Proxy server username
    #     :password   - Proxy server password
    # :ssl - Hash of options for configuring SSL requests.
    #: (Connection connection, Request request) -> Env
    def build_env(connection, request)
      exclusive_url = connection.build_exclusive_url(
        request.path, request.params,
        request.options.params_encoder
      )

      Env.for_request(request, exclusive_url, connection)
    end

    private

    # The Handler class of this class, looked up on each call, so that a subclass can define its own.
    # It replaces +self.class::Handler+, which Sorbet rejects as a dynamic constant reference. It is
    # untyped because Sorbet rejects a splat after another argument, as in +new(klass, *args)+, on
    # a receiver it knows.
    #: -> untyped
    def handler_class
      self.class.const_get(:Handler)
    end

    # The builder, for calls Sorbet cannot check: it rejects +...+ after another argument, as in
    # +insert(index + 1, ...)+, on a receiver it knows (error 7019). Those calls are made with
    # +untyped_self.__send__(:name, ...)+, which dispatches like the call with an implicit receiver
    # (it reaches a private or overridden method) and allocates nothing more.
    #: -> untyped
    def untyped_self
      self
    end

    #: -> void
    def raise_if_locked
      raise StackLocked, LOCK_ERR if locked?
    end

    #: (Module klass) -> void
    def raise_if_adapter(klass)
      return unless klass <= Faraday::Adapter

      raise 'Adapter should be set using the `adapter` method, not `use`'
    end

    #: -> void
    def ensure_adapter!
      raise MISSING_ADAPTER_ERROR unless @adapter
    end

    # Looks the class up in +mod+ and calls +use+ with it. +mod+ is Faraday::Middleware, Request or
    # Response, which extend {MiddlewareRegistry}, so it is untyped (Sorbet only knows +Module+).
    # It has no signature, like the other methods that forward +...+ (it is private, so it is
    # not in rbi/faraday.rbi either).
    def use_symbol(mod, key, ...)
      untyped_self.__send__(:use, mod.lookup_middleware(key), ...)
    end

    #: ((Integer | Handler | Module | String | Symbol) index) -> Integer
    def assert_index(index)
      idx = index.is_a?(Integer) ? index : @handlers.index(index)
      raise "No such handler: #{index.inspect}" unless idx

      idx
    end
  end
end

# This file stays at +typed: true+. +use+, +request+, +response+, +insert+, +insert_after+, +swap+
# and +use_symbol+ forward their arguments with +...+, which cannot have a comment signature
# (errors 5003 and 3552), so +typed: strict+ reports them as methods without a signature
# (error 7017). Rewriting them with +*args, **kwargs, &block+ would allocate more on each call.
# The public ones are signed in rbi/faraday.rbi.
