# typed: strict
# frozen_string_literal: true

require 'cgi/escape'
require 'cgi/util' if RUBY_VERSION < '3.5'
require 'date'
require 'set'
require 'forwardable'
require 'faraday/version'
require 'faraday/methods'
require 'faraday/error'
require 'faraday/middleware_registry'
require 'faraday/app'
require 'faraday/params_encoder'
require 'faraday/utils'
require 'faraday/options_like'
require 'faraday/base_options'
require 'faraday/struct_compat'
require 'faraday/options'
require 'faraday/connection'
require 'faraday/rack_builder'
require 'faraday/parameters'
require 'faraday/middleware'
require 'faraday/adapter'
require 'faraday/request'
require 'faraday/response'
require 'faraday/net_http'
# This is the main namespace for Faraday.
#
# It provides methods to create {Connection} objects, and HTTP-related
# methods to use directly.
#
# @example Helpful class methods for easy usage
#   Faraday.get "http://faraday.com"
#
# @example Helpful class method `.new` to create {Connection} objects.
#   conn = Faraday.new "http://faraday.com"
#   conn.get '/'
#
module Faraday
  CONTENT_TYPE = 'Content-Type'

  class << self
    # The root path that Faraday is being loaded from.
    #
    # This is the root from where the libraries are auto-loaded.
    #
    # @return [String]
    #: String
    attr_reader :root_path

    # This writer is not +attr_writer+: a variable that is not set in an
    # +initialize+ can only be declared nilable or +untyped+ in strict mode, and
    # the reader is typed as set. So the writer is written out, with the type of
    # its parameter, and the variable is +untyped+.

    # Sets the root path that Faraday is being loaded from.
    #
    # @param value [String]
    # @return [String]
    #: (String value) -> String
    def root_path=(value) # rubocop:disable Style/TrivialAccessors
      @root_path = value #: untyped
    end

    # Gets or sets the path that the Faraday libs are loaded from.
    # @return [String]
    #: String
    attr_reader :lib_path

    # Written out like +root_path=+, see the note there.

    # Sets the path that the Faraday libs are loaded from.
    #
    # @param value [String]
    # @return [String]
    #: (String value) -> String
    def lib_path=(value) # rubocop:disable Style/TrivialAccessors
      @lib_path = value #: untyped
    end

    # @overload default_adapter
    #   Gets the Symbol key identifying a default Adapter to use
    #   for the default {Faraday::Connection}. Defaults to `:net_http`.
    #   It is +nil+ only after +default_adapter = nil+, which the specs use to reset it.
    #   @return [Symbol, Class] the default adapter
    # @overload default_adapter=(adapter)
    #   Updates default adapter while resetting {.default_connection}.
    #   @param adapter [Symbol, Class, nil]
    #   @return [void]
    #: Symbol | Class[untyped]
    attr_reader :default_adapter

    # Option for the default_adapter, passed to it as keyword arguments (so not
    # +nil+: +**nil+ raises on Ruby before 3.3).
    #   @return [Hash] default_adapter options
    #: Hash[Symbol, untyped]
    attr_reader :default_adapter_options

    # Written out like +root_path=+, see the note there.

    # Sets the options for the default_adapter.
    #
    # @param value [Hash] passed to the adapter as keyword arguments
    # @return [Hash]
    #: (Hash[Symbol, untyped] value) -> Hash[Symbol, untyped]
    def default_adapter_options=(value) # rubocop:disable Style/TrivialAccessors
      @default_adapter_options = value #: untyped
    end

    # Documented below, see default_connection
    #: Connection?
    attr_writer :default_connection

    # Tells Faraday to ignore the environment proxy (http_proxy).
    # Defaults to `false`.
    # @return [Boolean]
    #: bool
    attr_reader :ignore_env_proxy

    # Written out like +root_path=+, see the note there.

    # Tells Faraday whether to ignore the environment proxy (http_proxy).
    #
    # @param value [Boolean]
    # @return [Boolean]
    #: (bool value) -> bool
    def ignore_env_proxy=(value) # rubocop:disable Style/TrivialAccessors
      @ignore_env_proxy = value #: untyped
    end

    # Initializes a new {Connection}.
    #
    # @param url [String, URI, Hash, Faraday::ConnectionOptions, nil] The optional
    #           String base URL to use as a prefix for all requests.  Can also be
    #           the options Hash. Any of these values will be set on every
    #           request made, unless overridden for a specific request.
    # @param options [Hash, Faraday::ConnectionOptions]
    # @option options [String] :url Base URL
    # @option options [Hash] :params Hash of unencoded URI query params.
    # @option options [Hash] :headers Hash of unencoded HTTP headers.
    # @option options [Hash] :request Hash of request options.
    # @option options [Hash] :ssl Hash of SSL options.
    # @option options [Hash] :proxy Hash of Proxy options.
    # @return [Faraday::Connection]
    #
    # @example With an URL argument
    #   Faraday.new 'http://faraday.com'
    #   # => Faraday::Connection to http://faraday.com
    #
    # @example With an URL argument and an options hash
    #   Faraday.new 'http://faraday.com', params: { page: 1 }
    #   # => Faraday::Connection to http://faraday.com?page=1
    #
    # @example With everything in an options hash
    #   Faraday.new url: 'http://faraday.com',
    #               params: { page: 1 }
    #   # => Faraday::Connection to http://faraday.com?page=1
    #: (
    #|   ?(String | URI::Generic | Hash[String | Symbol, untyped] | ConnectionOptions)? url,
    #|   ?(Hash[String | Symbol, untyped] | ConnectionOptions) options
    #| ) ?{ (Connection) -> void } -> Connection
    def new(url = nil, options = {}, &block)
      options = Utils.deep_merge(default_connection_options, options)
      Faraday::Connection.new(url, options, &block)
    end

    # Documented elsewhere, see default_adapter reader
    #: ((Symbol | Class[untyped])? adapter) -> void
    def default_adapter=(adapter)
      @default_connection = nil
      @default_adapter = adapter #: untyped
    end

    #: (Symbol symbol, ?bool include_private) -> bool
    def respond_to_missing?(symbol, include_private = false)
      default_connection.respond_to?(symbol, include_private) || super
    end

    # @overload default_connection
    #   Gets the default connection used for simple scripts.
    #   @return [Faraday::Connection] a connection configured with
    #   the default_adapter.
    # @overload default_connection=(connection)
    #   @param connection [Faraday::Connection]
    #   Sets the default {Faraday::Connection} for simple scripts that
    #   access the Faraday constant directly, such as
    #   <code>Faraday.get "https://faraday.com"</code>.
    #: -> Connection
    def default_connection
      @default_connection ||= Connection.new(default_connection_options)
    end

    # Gets the default connection options used when calling {Faraday#new}.
    #
    # @return [Faraday::ConnectionOptions]
    #: -> ConnectionOptions
    def default_connection_options # steep:ignore MethodBodyTypeMismatch
      @default_connection_options ||= ConnectionOptions.new #: ConnectionOptions?
    end

    # Sets the default options used when calling {Faraday#new}.
    #
    # @param options [Hash, Faraday::ConnectionOptions, nil]
    #: ((Hash[String | Symbol, untyped] | ConnectionOptions)? options) -> void
    def default_connection_options=(options)
      @default_connection = nil
      @default_connection_options = ConnectionOptions.from(options)
    end

    # The HTTP verb methods below are forwarded to {.default_connection}. They
    # take the same arguments as their {Faraday::Connection} counterparts.
    # Defining them here rather than relying on {method_missing} keeps them
    # visible to `Faraday.methods`, `pry`'s `ls`, documentation tools and
    # editor autocomplete.

    # Makes a GET HTTP request on the {.default_connection}.
    # See {Faraday::Connection#get}.
    #
    # @param url [String, URI, nil]
    # @param params [Hash, nil]
    # @param headers [Hash, nil]
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?Hash[String | Symbol, untyped]? params,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def get(url = nil, params = nil, headers = nil, &block)
      default_connection.get(url, params, headers, &block)
    end

    # Makes a HEAD HTTP request on the {.default_connection}.
    # See {Faraday::Connection#head}.
    #
    # @param url [String, URI, nil]
    # @param params [Hash, nil]
    # @param headers [Hash, nil]
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?Hash[String | Symbol, untyped]? params,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def head(url = nil, params = nil, headers = nil, &block)
      default_connection.head(url, params, headers, &block)
    end

    # Makes a DELETE HTTP request on the {.default_connection}.
    # See {Faraday::Connection#delete}.
    #
    # @param url [String, URI, nil]
    # @param params [Hash, nil]
    # @param headers [Hash, nil]
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?Hash[String | Symbol, untyped]? params,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def delete(url = nil, params = nil, headers = nil, &block)
      default_connection.delete(url, params, headers, &block)
    end

    # Makes a TRACE HTTP request on the {.default_connection}.
    # See {Faraday::Connection#trace}.
    #
    # @param url [String, URI, nil]
    # @param params [Hash, nil]
    # @param headers [Hash, nil]
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?Hash[String | Symbol, untyped]? params,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def trace(url = nil, params = nil, headers = nil, &block)
      default_connection.trace(url, params, headers, &block)
    end

    # Makes a POST HTTP request on the {.default_connection}.
    # See {Faraday::Connection#post}.
    #
    # @param url [String, URI, nil]
    # @param body [Object, nil] a String, or anything a request middleware can
    #   encode (such as a Hash)
    # @param headers [Hash, nil]
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?untyped body,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def post(url = nil, body = nil, headers = nil, &block)
      default_connection.post(url, body, headers, &block)
    end

    # Makes a PUT HTTP request on the {.default_connection}.
    # See {Faraday::Connection#put}.
    #
    # @param url [String, URI, nil]
    # @param body [Object, nil] a String, or anything a request middleware can
    #   encode (such as a Hash)
    # @param headers [Hash, nil]
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?untyped body,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def put(url = nil, body = nil, headers = nil, &block)
      default_connection.put(url, body, headers, &block)
    end

    # Makes a PATCH HTTP request on the {.default_connection}.
    # See {Faraday::Connection#patch}.
    #
    # @param url [String, URI, nil]
    # @param body [Object, nil] a String, or anything a request middleware can
    #   encode (such as a Hash)
    # @param headers [Hash, nil]
    # @yield [Faraday::Request] for further request customizations
    # @return [Faraday::Response]
    #: (
    #|   ?(String | URI::Generic)? url,
    #|   ?untyped body,
    #|   ?Hash[String | Symbol, untyped]? headers
    #| ) ?{ (Request) -> void } -> Response
    def patch(url = nil, body = nil, headers = nil, &block)
      default_connection.patch(url, body, headers, &block)
    end

    private

    # Internal: Proxies method calls on the Faraday constant to
    # .default_connection.
    #: (Symbol name, *untyped args) ?{ (*untyped) -> untyped } -> untyped
    def method_missing(name, *args, &block)
      if default_connection.respond_to?(name)
        # Untyped, because Sorbet rejects a splat after another argument in a call to `send`.
        connection = default_connection #: untyped
        connection.send(name, *args, &block)
      else
        super
      end
    end
  end

  self.ignore_env_proxy = false
  self.root_path = File.expand_path __dir__
  self.lib_path = File.expand_path 'faraday', __dir__
  self.default_adapter = :net_http
  self.default_adapter_options = {}
end
