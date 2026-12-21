# typed: strict
# frozen_string_literal: true

module Faraday
  # Connection objects manage the default properties and the middleware
  # stack for fulfilling an HTTP request.
  #
  # @example
  #
  #   conn = Faraday::Connection.new 'http://httpbingo.org'
  #
  #   # GET http://httpbingo.org/nigiri
  #   conn.get 'nigiri'
  #   # => #<Faraday::Response>
  #
  class Connection
    # A Set of allowed HTTP verbs.
    METHODS = Set.new %i[get post put delete head patch options trace] #: Set[Symbol]
    # The value of the User-Agent header that a connection sends by default.
    USER_AGENT = "Faraday v#{VERSION}".freeze #: String

    # @return [Faraday::Utils::ParamsHash] URI query unencoded key/value pairs.
    #: Utils::ParamsHash
    attr_reader :params

    # @return [Faraday::Utils::Headers] unencoded HTTP header key/value pairs.
    #: Utils::Headers
    attr_reader :headers

    # @return [URI] a URI with the prefix used for all requests from this
    #   Connection. This includes a default host name, scheme, port, and path.
    #: URI::Generic
    attr_reader :url_prefix

    # @return [Faraday::RackBuilder] Builder for this Connection.
    #: RackBuilder
    attr_reader :builder

    # @return [Faraday::SSLOptions] SSL options.
    #: SSLOptions
    attr_reader :ssl

    # @return [Object, nil] the parallel manager for this Connection, while it
    #   runs requests in parallel.
    #: untyped
    attr_reader :parallel_manager

    # Sets the default parallel manager for this connection.
    #: untyped
    attr_writer :default_parallel_manager

    # @return [Faraday::ProxyOptions, nil] proxy options.
    #: ProxyOptions?
    attr_reader :proxy

    # Initializes a new Faraday::Connection.
    #
    # @param url [URI, String, Hash, Faraday::ConnectionOptions, nil] URI or String
    #           base URL to use as a prefix for all requests (optional). It can
    #           also be the options Hash.
    # @param options [Hash, Faraday::ConnectionOptions, nil]
    # @option options [URI, String] :url ('http:/') URI or String base URL
    # @option options [Hash<String => String>] :params URI query unencoded
    #                 key/value pairs.
    # @option options [Hash<String => String>] :headers Hash of unencoded HTTP
    #                 header key/value pairs.
    # @option options [Hash] :request Hash of request options.
    # @option options [Hash] :ssl Hash of SSL options.
    # @option options [Hash, URI, String] :proxy proxy options, either as a URL
    #                 or as a Hash
    # @option options [URI, String] :proxy[:uri]
    # @option options [String] :proxy[:user]
    # @option options [String] :proxy[:password]
    # @yield [self] after all setup has been done
    #: (
    #|   ?(String | URI::Generic | Hash[String | Symbol, untyped] | ConnectionOptions)? url,
    #|   ?(Hash[String | Symbol, untyped] | ConnectionOptions)? options
    #| ) ?{ (Connection) -> void } -> void
    def initialize(url = nil, options = nil, &block)
      options = ConnectionOptions.from(options)

      if url.is_a?(Hash) || url.is_a?(ConnectionOptions)
        options = Utils.deep_merge(options, url)
        url     = options.url
      end

      @parallel_manager = nil #: untyped
      @headers = Utils::Headers.new #: Utils::Headers
      @params  = Utils::ParamsHash.new #: Utils::ParamsHash
      @options = options.request #: RequestOptions
      @ssl = options.ssl #: SSLOptions
      @default_parallel_manager = options.parallel_manager
      @manual_proxy = nil #: bool?

      # Untyped: ConnectionOptions#builder accepts an instance of a custom
      # builder class, not only a RackBuilder.
      @builder = options.builder || begin
        # pass an empty block to Builder so it doesn't assume default middleware
        options.new_builder(block_given? ? proc { |b| } : nil)
      end #: untyped

      self.url_prefix = url || 'http:/'

      @params.update(options.params)   if options.params
      @headers.update(options.headers) if options.headers

      initialize_proxy(url, options)

      yield(self) if block_given?

      @headers[:user_agent] ||= USER_AGENT
    end

    # @param url [String, URI, nil]
    # @param options [Faraday::ConnectionOptions]
    # @return [void]
    #: ((String | URI::Generic)? url, ConnectionOptions options) -> void
    def initialize_proxy(url, options)
      @manual_proxy = !!options.proxy
      @proxy =
        if options.proxy
          ProxyOptions.from(options.proxy)
        else
          proxy_from_env(url)
        end #: ProxyOptions?
    end

    # Sets the Hash of URI query unencoded key/value pairs.
    # @param hash [Hash]
    #: (Hash[String | Symbol, untyped] hash) -> void
    def params=(hash)
      @params.replace hash
    end

    # Sets the Hash of unencoded HTTP header key/value pairs.
    # @param hash [Hash]
    #: (Hash[String | Symbol, untyped] hash) -> void
    def headers=(hash)
      @headers.replace hash
    end

    # Not used by Faraday any more: kept for code that reopens this class and calls +def_delegator+.
    extend Forwardable

    # Adds a middleware to the stack, see {RackBuilder#use}.
    #
    # @param klass [Module, Symbol] the middleware class, or a Symbol registered
    #   with {Faraday::Middleware.register_middleware}
    # @param args [Array<Object>] the arguments for +klass.new+, after the app
    # @param kwargs [Hash{Symbol => Object}] the keyword arguments for +klass.new+
    # @yield the block for +klass.new+, whatever it expects
    #: ((Module[untyped] | Symbol) klass, *untyped args, **untyped kwargs) ?{ (untyped) -> untyped } -> untyped
    def use(klass, *args, **kwargs, &block)
      # Untyped, here and in the next three methods: Sorbet rejects a splat after another
      # argument (error 7019).
      stack = builder #: untyped
      stack.use(klass, *args, **kwargs, &block)
    end

    # Adds a request middleware to the stack, see {RackBuilder#request}.
    #
    # @param key [Symbol] a Symbol registered with {Faraday::Request.register_middleware}
    # @param args [Array<Object>] the arguments for the middleware class, after the app
    # @param kwargs [Hash{Symbol => Object}] the keyword arguments for the middleware class
    # @yield the block for the middleware class, whatever it expects
    #: (Symbol key, *untyped args, **untyped kwargs) ?{ (untyped) -> untyped } -> untyped
    def request(key, *args, **kwargs, &block)
      stack = builder #: untyped
      stack.request(key, *args, **kwargs, &block)
    end

    # Adds a response middleware to the stack, see {RackBuilder#response}.
    #
    # @param key [Symbol] a Symbol registered with {Faraday::Response.register_middleware}
    # @param args [Array<Object>] the arguments for the middleware class, after the app
    # @param kwargs [Hash{Symbol => Object}] the keyword arguments for the middleware class
    # @yield the block for the middleware class, whatever it expects
    #: (Symbol key, *untyped args, **untyped kwargs) ?{ (untyped) -> untyped } -> untyped
    def response(key, *args, **kwargs, &block)
      stack = builder #: untyped
      stack.response(key, *args, **kwargs, &block)
    end

    # Sets the adapter of the stack, or returns it when called without arguments, see
    # {RackBuilder#adapter}.
    #
    # @param klass [Module, String, Symbol, nil] the adapter class, its name, or a Symbol registered
    #   with {Faraday::Adapter.register_middleware}. Without it, the current adapter is returned.
    # @param args [Array<Object>] the arguments for +klass.new+, after the app
    # @param kwargs [Hash{Symbol => Object}] the keyword arguments for +klass.new+
    # @yield the configuration block for +klass.new+, whatever the adapter expects
    # @return [RackBuilder::Handler, nil] the adapter, if there is one
    #: (
    #|   ?(Module[untyped] | String | Symbol)? klass, *untyped args, **untyped kwargs
    #| ) ?{ (untyped) -> untyped } -> RackBuilder::Handler?
    def adapter(klass = RackBuilder::NO_ARGUMENT, *args, **kwargs, &block)
      stack = builder #: untyped
      stack.adapter(klass, *args, **kwargs, &block)
    end

    # @return [Faraday::App] the app of the stack, see {RackBuilder#app}
    #: -> (App & Object)
    def app
      builder.app
    end

    # Closes the underlying resources and/or connections. In the case of
    # persistent connections, this closes all currently open connections
    # but does not prevent new connections from being made.
    #
    # @return [void]
    #: -> void
    def close
      # Untyped: +close+ is not part of {App}, the adapter and the middleware have it.
      stack = app #: untyped
      stack.close
    end

    # Makes a GET HTTP request without a body.
    #
    # @param url [String, URI, nil] The optional String base URL to use as a prefix for
    #            all requests.
    # @param params [Hash, nil] Hash of URI query unencoded key/value pairs.
    # @param headers [Hash, nil] unencoded HTTP header key/value pairs.
    #
    # @example
    #   conn.get '/items', { page: 1 }, :accept => 'application/json'
    #
    #   # ElasticSearch example sending a body with GET.
    #   conn.get '/twitter/tweet/_search' do |req|
    #     req.headers[:content_type] = 'application/json'
    #     req.params[:routing] = 'kimchy'
    #     req.body = JSON.generate(query: {...})
    #   end
    #
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?Hash[String | Symbol, untyped]? params,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def get(url = nil, params = nil, headers = nil, &block)
      run_request(:get, url, nil, headers) do |request|
        request.params.update(params) if params
        yield request if block_given?
      end
    end

    # Makes a HEAD HTTP request without a body.
    #
    # @param url [String, URI, nil] The optional String base URL to use as a prefix for
    #            all requests.
    # @param params [Hash, nil] Hash of URI query unencoded key/value pairs.
    # @param headers [Hash, nil] unencoded HTTP header key/value pairs.
    #
    # @example
    #   conn.head '/items/1'
    #
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?Hash[String | Symbol, untyped]? params,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def head(url = nil, params = nil, headers = nil, &block)
      run_request(:head, url, nil, headers) do |request|
        request.params.update(params) if params
        yield request if block_given?
      end
    end

    # Makes a DELETE HTTP request without a body.
    #
    # @param url [String, URI, nil] The optional String base URL to use as a prefix for
    #            all requests.
    # @param params [Hash, nil] Hash of URI query unencoded key/value pairs.
    # @param headers [Hash, nil] unencoded HTTP header key/value pairs.
    #
    # @example
    #   conn.delete '/items/1'
    #
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?Hash[String | Symbol, untyped]? params,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def delete(url = nil, params = nil, headers = nil, &block)
      run_request(:delete, url, nil, headers) do |request|
        request.params.update(params) if params
        yield request if block_given?
      end
    end

    # Makes a TRACE HTTP request without a body.
    #
    # @param url [String, URI, nil] The optional String base URL to use as a prefix for
    #            all requests.
    # @param params [Hash, nil] Hash of URI query unencoded key/value pairs.
    # @param headers [Hash, nil] unencoded HTTP header key/value pairs.
    #
    # @example
    #   conn.trace '/items/1'
    #
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?Hash[String | Symbol, untyped]? params,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def trace(url = nil, params = nil, headers = nil, &block)
      run_request(:trace, url, nil, headers) do |request|
        request.params.update(params) if params
        yield request if block_given?
      end
    end

    # The two forms return different types, and Sorbet cannot overload a method in
    # a .rb file, so both are typed as +untyped+: a more precise type would break
    # the callers of the other form.

    # @overload options()
    #   Returns current Connection options.
    #   @return [Faraday::RequestOptions]
    #
    # @overload options(url, params = nil, headers = nil)
    #   Makes an OPTIONS HTTP request to the given URL.
    #   @param url [String, URI, nil] String base URL to use as a prefix for all requests.
    #   @param params [Hash, nil] Hash of URI query unencoded key/value pairs.
    #   @param headers [Hash, nil] unencoded HTTP header key/value pairs.
    #   @yield [Faraday::Request] for further request customizations
    #   @return [Faraday::Response]
    #
    # @example
    #   conn.options.timeout = 5
    #   conn.options '/items/1'
    #: (*untyped args) ?{ (Request) -> void } -> untyped
    def options(*args, &block)
      return @options if args.empty?

      url, params, headers = *args
      run_request(:options, url, nil, headers) do |request|
        request.params.update(params) if params
        yield request if block_given?
      end
    end

    # Makes a POST HTTP request with a body.
    #
    # @param url [String, URI, nil] The optional String base URL to use as a prefix for
    #            all requests.
    # @param body [Object, nil] body for the request, a String or anything a
    #            request middleware can encode (such as a Hash).
    # @param headers [Hash, nil] unencoded HTTP header key/value pairs.
    #
    # @example
    #   conn.post '/items', data, content_type: 'application/json'
    #
    #   # Simple ElasticSearch indexing sample.
    #   conn.post '/twitter/tweet' do |req|
    #     req.headers[:content_type] = 'application/json'
    #     req.params[:routing] = 'kimchy'
    #     req.body = JSON.generate(user: 'kimchy', ...)
    #   end
    #
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?untyped body,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def post(url = nil, body = nil, headers = nil, &block)
      run_request(:post, url, body, headers, &block)
    end

    # Makes a PUT HTTP request with a body.
    #
    # @param url [String, URI, nil] The optional String base URL to use as a prefix for
    #            all requests.
    # @param body [Object, nil] body for the request, a String or anything a
    #            request middleware can encode (such as a Hash).
    # @param headers [Hash, nil] unencoded HTTP header key/value pairs.
    #
    # @example
    #   conn.put '/products/123', data, content_type: 'application/json'
    #
    #   # Star a gist.
    #   conn.put 'https://api.github.com/gists/GIST_ID/star' do |req|
    #     req.headers['Accept'] = 'application/vnd.github+json'
    #     req.headers['Authorization'] = 'Bearer <YOUR-TOKEN>'
    #     req.headers['X-GitHub-Api-Version'] = '2022-11-28'
    #   end
    #
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?untyped body,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def put(url = nil, body = nil, headers = nil, &block)
      run_request(:put, url, body, headers, &block)
    end

    # Makes a PATCH HTTP request with a body.
    #
    # @param url [String, URI, nil] The optional String base URL to use as a prefix for
    #            all requests.
    # @param body [Object, nil] body for the request, a String or anything a
    #            request middleware can encode (such as a Hash).
    # @param headers [Hash, nil] unencoded HTTP header key/value pairs.
    #
    # @example
    #   conn.patch '/products/123', data, content_type: 'application/json'
    #
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?untyped body,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def patch(url = nil, body = nil, headers = nil, &block)
      run_request(:patch, url, body, headers, &block)
    end

    # Check if the adapter is parallel-capable.
    #
    # @yield if the adapter isn't parallel-capable, or if no adapter is set yet.
    #
    # @return [Object, nil] a parallel manager or nil if yielded
    # @api private
    #: ?{ -> untyped } -> untyped
    def default_parallel_manager(&block)
      @default_parallel_manager ||= begin
        adapter = @builder.adapter.klass if @builder.adapter

        if support_parallel?(adapter)
          adapter.setup_parallel_manager
        elsif block_given?
          yield
        end
      end
    end

    # Determine if this Faraday::Connection is currently making parallel
    # requests, i.e. if it is called inside an {#in_parallel} block.
    # Use {#support_parallel?} to check if the adapter can make parallel
    # requests at all.
    #
    # @return [Boolean]
    #: -> bool
    def in_parallel?
      !!@parallel_manager
    end

    # Sets up the parallel manager to make a set of requests.
    #
    # @param manager [Object] The parallel manager that this Connection's
    #                Adapter uses.
    #
    # @yield a block to execute multiple requests.
    # @return [void]
    #: (?untyped manager) { -> void } -> void
    def in_parallel(manager = nil, &block)
      previous_manager = @parallel_manager
      @parallel_manager = manager || previous_manager || default_parallel_manager do
        # caller[2, 10] is nil only past the end of the stack, which this block is never at.
        # @type var backtrace: Array[String]
        backtrace = caller[2, 10] #: as !nil
        warn('Warning: `in_parallel` called but no parallel-capable adapter ' \
             'on Faraday stack', backtrace.join("\n"))
        nil
      end
      return yield unless @parallel_manager && !@parallel_manager.equal?(previous_manager)

      if @parallel_manager.respond_to?(:execute)
        # Execute is the new method that is responsible for executing the block.
        @parallel_manager.execute(&block)
      else
        # TODO: Old behaviour, deprecate and remove in 3.0
        yield
        @parallel_manager.run
      end
    ensure
      @parallel_manager = previous_manager
    end

    # Sets the Hash proxy options.
    #
    # @param new_value [String, URI, Hash, Faraday::ProxyOptions, nil] the proxy
    #   URL, or its options. +nil+ disables the proxy, including the one from
    #   the environment.
    #: (
    #|   (String | URI::Generic | Hash[String | Symbol, untyped] | ProxyOptions)? new_value
    #| ) -> void
    def proxy=(new_value)
      @manual_proxy = true
      @proxy = new_value ? ProxyOptions.from(new_value) : nil
    end

    # @return [String, nil] the scheme of {#url_prefix}, which is always a URI: +nil+ when
    #   that URI has no scheme (a relative URL has none)
    #: -> String?
    def scheme
      url_prefix.scheme
    end

    # @param scheme [String, nil] the new scheme of {#url_prefix}
    #: (String? scheme) -> void
    def scheme=(scheme)
      url_prefix.scheme = scheme
    end

    # @return [String, nil] the host of {#url_prefix}, which is always a URI: +nil+ when
    #   that URI has no host (+Faraday.new+ without a URL has none)
    #: -> String?
    def host
      url_prefix.host
    end

    # @param host [String, nil] the new host of {#url_prefix}
    #: (String? host) -> void
    def host=(host)
      url_prefix.host = host
    end

    # @return [Integer, nil] the port of {#url_prefix}, which is always a URI: +nil+ when
    #   that URI has no port (a relative URL has none)
    #: -> Integer?
    def port
      url_prefix.port
    end

    # @param port [Integer, String, nil] the new port of {#url_prefix}
    #: ((Integer | String)? port) -> void
    def port=(port)
      # Sorbet's signature of URI::Generic#port= only takes an Integer, URI also takes a String.
      uri = url_prefix #: untyped
      uri.port = port
    end

    # @return [String] the path of {#url_prefix}
    #: -> String
    def path_prefix # steep:ignore MethodBodyTypeMismatch
      # nil only for an opaque URI (mailto:), which a connection never has.
      url_prefix.path #: as !nil
    end

    # Parses the given URL with URI and stores the individual
    # components in this connection. These components serve as defaults for
    # requests made by this connection.
    #
    # @param url [String, URI]
    # @param encoder [Object]
    #
    # @example
    #
    #   conn = Faraday::Connection.new { ... }
    #   conn.url_prefix = "https://httpbingo.org/api"
    #   conn.scheme      # => https
    #   conn.path_prefix # => "/api"
    #
    #   conn.get("nigiri?page=2") # accesses https://httpbingo.org/api/nigiri
    #: ((String | URI::Generic) url, ?untyped encoder) -> void
    def url_prefix=(url, encoder = nil)
      uri = Utils.URI(url.to_s)
      @url_prefix = uri #: untyped
      self.path_prefix = uri.path

      params.merge_query(uri.query, encoder)
      uri.query = nil

      with_uri_credentials(uri) do |user, password|
        set_basic_auth(user, password)
        uri.user = uri.password = nil
      end

      @proxy = proxy_from_env(url) unless @manual_proxy
    end

    # @param user [String]
    # @param password [String]
    # @return [void]
    #: (String user, String password) -> void
    def set_basic_auth(user, password)
      header = Faraday::Utils.basic_header_from(user, password)
      headers[Faraday::Request::Authorization::KEY] = header
    end

    # Sets the path prefix and ensures that it always has a leading
    # slash.
    #
    # @param value [String, nil]
    #
    # @return [void]
    #: (String? value) -> void
    def path_prefix=(value)
      url_prefix.path = if value
                          value = "/#{value}" unless value[0, 1] == '/'
                          value
                        end
    end

    # Takes a relative url for a request and combines it with the defaults
    # set on the connection instance.
    #
    # @param url [String, URI, nil]
    # @param extra_params [Hash, nil]
    #
    # @example
    #   conn = Faraday::Connection.new { ... }
    #   conn.url_prefix = "https://httpbingo.org/api?token=abc"
    #   conn.scheme      # => https
    #   conn.path_prefix # => "/api"
    #
    #   conn.build_url("nigiri?page=2")
    #   # => https://httpbingo.org/api/nigiri?token=abc&page=2
    #
    #   conn.build_url("nigiri", page: 2)
    #   # => https://httpbingo.org/api/nigiri?token=abc&page=2
    #
    # @return [URI]
    #: (?(String | URI::Generic)? url, ?Hash[String | Symbol, untyped]? extra_params) -> URI::Generic
    def build_url(url = nil, extra_params = nil)
      uri = build_exclusive_url(url)

      query_values = params.dup.merge_query(uri.query, options.params_encoder)
      query_values.update(extra_params) if extra_params
      uri.query =
        if query_values.empty?
          nil
        else
          query_values.to_query(options.params_encoder)
        end

      uri
    end

    # Builds and runs the Faraday::Request.
    #
    # @param method [Symbol] HTTP method.
    # @param url [String, URI, nil] String or URI to access.
    # @param body [Object, nil] The request body that will eventually be converted to
    #             a string; middlewares can be used to support more complex types.
    # @param headers [Hash, nil] unencoded HTTP header key/value pairs.
    #
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   Symbol method,
    #|   (String | URI::Generic)? url,
    #|   untyped body,
    #|   Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def run_request(method, url, body, headers, &block)
      unless METHODS.include?(method)
        raise ArgumentError, "unknown http method: #{method}"
      end

      request = build_request(method) do |req|
        req.options.proxy = proxy_for_request(url)
        req.url(url)                if url
        req.headers.update(headers) if headers
        req.body = body             unless body.nil?
        yield(req) if block_given?
      end

      builder.build_response(self, request)
    end

    # Creates and configures the request object.
    #
    # @param method [Symbol]
    #
    # @yield [Faraday::Request] if block given
    # @return [Faraday::Request]
    #: (Symbol method) ?{ (Request) -> void } -> Request
    def build_request(method, &block)
      Request.create(method) do |req|
        req.params  = params.dup
        req.headers = headers.dup
        req.options = options.dup
        yield(req) if block_given?
      end
    end

    # Build an absolute URL based on url_prefix.
    #
    # @param url [String, URI, nil]
    # @param params [Faraday::Utils::ParamsHash, nil] A Faraday::Utils::ParamsHash to
    #               replace the query values
    #          of the resulting url (default: nil).
    # @param params_encoder [Object, nil] the encoder of the query, the one of
    #               the connection options by default.
    #
    # @return [URI]
    #: (?(String | URI::Generic)? url, ?Utils::ParamsHash? params, ?untyped params_encoder) -> URI::Generic
    def build_exclusive_url(url = nil, params = nil, params_encoder = nil)
      # A duck check, as custom URI parsers return other classes than URI::Generic.
      untyped_url = url #: untyped
      url = nil if untyped_url.respond_to?(:empty?) && untyped_url.empty?
      base = url_prefix.dup
      if url
        # The path of the prefix is nil only after path_prefix = nil.
        # @type var base_path: String
        base_path = base.path #: as !nil
        base.path = "#{base.path}/" unless base_path.end_with?('/') # ensure trailing slash
      end
      url = url.to_s if url.respond_to?(:host)
      # Ensure relative url will be parsed correctly (such as `service:search` or `//evil.com`)
      url = "./#{url}" if url.respond_to?(:start_with?) &&
                          (url.start_with?('//') || # steep:ignore NoMethod
                           !url.start_with?('http://', 'https://', '/', './', '../')) # steep:ignore NoMethod
      uri = url ? base + url : base
      if params
        uri.query = params.to_query(params_encoder || options.params_encoder)
      end
      uri.query = nil if uri.query && uri.query.empty?
      uri
    end

    # Creates a duplicate of this Faraday::Connection.
    #
    # @return [Faraday::Connection] a connection of the same class as this one
    #: -> self
    def dup # steep:ignore MethodBodyTypeMismatch
      self.class.new(build_exclusive_url,
                     headers: headers.dup,
                     params: params.dup,
                     builder: builder.dup,
                     ssl: ssl.dup,
                     request: options.dup).tap { |copy| copy.proxy = proxy if @manual_proxy }
    end

    # Yields username and password extracted from a URI if they both exist.
    #
    # @param uri [URI]
    # @yield [username, password] any username and password
    # @yieldparam username [String] any username from URI
    # @yieldparam password [String] any password from URI
    # @return [void]
    # @api private
    #: (URI::Generic uri) { (String, String) -> void } -> void
    def with_uri_credentials(uri, &block)
      return unless uri.user && uri.password

      # Steep does not narrow +uri.user+ and +uri.password+ to String after the check above.
      # steep:ignore:start
      yield(URI::DEFAULT_PARSER.unescape(uri.user), URI::DEFAULT_PARSER.unescape(uri.password))
      # steep:ignore:end
    end

    # @param url [String, URI, nil]
    # @return [Faraday::ProxyOptions, nil] the proxy of the environment for the url
    #: ((String | URI::Generic)? url) -> ProxyOptions?
    def proxy_from_env(url)
      return if Faraday.ignore_env_proxy

      uri = nil
      case url
      when String
        uri = Utils.URI(url)
        uri = if uri.host.nil?
                find_default_proxy
              else
                URI.parse(uri.to_s).find_proxy
              end
      when URI::Generic
        uri = url.find_proxy
      when nil
        uri = find_default_proxy
      end
      ProxyOptions.from(uri) if uri
    end

    # @return [String, nil]
    #: -> String?
    def find_default_proxy
      uri = ENV.fetch('http_proxy', nil)
      return unless uri && !uri.empty?

      uri = "http://#{uri}" unless uri.match?(/^http/i)
      uri
    end

    # @param url [String, URI, nil]
    # @return [Faraday::ProxyOptions, nil]
    #: ((String | URI::Generic)? url) -> ProxyOptions?
    def proxy_for_request(url)
      return proxy if @manual_proxy

      if url && Utils.URI(url).absolute?
        proxy_from_env(url)
      else
        proxy
      end
    end

    # Determine if an adapter can make parallel requests.
    #
    # @param adapter [Class, nil] the adapter class to check. Defaults to the
    #                adapter of this Faraday::Connection.
    #
    # @return [Boolean, nil] +nil+ when the adapter's +supports_parallel?+ is +nil+
    #: (?untyped adapter) -> bool?
    def support_parallel?(adapter = @builder.adapter&.klass)
      adapter.respond_to?(:supports_parallel?) && adapter&.supports_parallel?
    end
  end
end
