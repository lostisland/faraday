# typed: strict
# frozen_string_literal: true

module Faraday
  # Used to setup URLs, params, headers, and the request body in a sane manner.
  #
  # @example
  #   @connection.post do |req|
  #     req.url 'http://localhost', 'a' => '1' # 'http://localhost?a=1'
  #     req.headers['b'] = '2' # Header
  #     req.params['c']  = '3' # GET Param
  #     req['b']         = '2' # also Header
  #     req.body = 'abc'
  #   end
  #
  class Request
    extend MiddlewareRegistry

    # The attribute names, in the order of {#initialize}.
    MEMBERS = %i[http_method path params headers body options].freeze

    # @return [Symbol] the HTTP method of the Request (+nil+ on a Request built
    #   by hand with +Request.new+, {Request.create} always sets it)
    #: Symbol
    attr_accessor :http_method

    # @return [URI, String, nil] the path, +nil+ until {#url} sets it
    #: (String | URI::Generic)?
    attr_accessor :path

    # @return [Faraday::Utils::ParamsHash] query parameters
    #: Utils::ParamsHash
    attr_reader :params

    # @return [Faraday::Utils::Headers] headers
    #: Utils::Headers
    attr_reader :headers

    # @return [Object, nil] body, usually a String. Request middleware (such as
    #   +:json+ or +:url_encoded+) turns a Hash or an Array into one.
    #: untyped
    attr_accessor :body

    # @return [RequestOptions] options
    #: RequestOptions
    attr_accessor :options

    # All arguments are optional, like the positional arguments of a Struct.
    #
    # @param http_method [Symbol, nil]
    # @param path [URI, String, nil]
    # @param params [Hash, nil]
    # @param headers [Hash, nil]
    # @param body [Object, nil]
    # @param options [RequestOptions, nil]
    #: (
    #|   ?Symbol? http_method,
    #|   ?(String | URI::Generic)? path,
    #|   ?Hash[String | Symbol, untyped]? params,
    #|   ?Hash[String | Symbol, untyped]? headers,
    #|   ?untyped body,
    #|   ?RequestOptions? options
    #| ) -> void
    def initialize(http_method = nil, path = nil, params = nil, headers = nil, body = nil, options = nil) # rubocop:disable Metrics/ParameterLists
      # Like a Struct, a bare Request.new leaves the attributes nil, but a Request
      # is only usable once Request.create and Connection#build_request have set
      # them, so the readers of http_method, params, headers and options are typed
      # as set. The instance variables are untyped to allow that.
      @http_method = http_method #: untyped
      @path = path
      @params = params #: untyped
      @headers = headers #: untyped
      @body = body
      @options = options #: untyped
    end

    # The attribute names, like +members+ of the Struct that +Request+ used to be.
    #
    # @deprecated Slated for removal in Faraday 3.0, use +MEMBERS+ instead.
    #   There is no runtime warning yet.
    # @return [Array<Symbol>] a new Array, so the caller can change it
    #: -> Array[Symbol]
    def self.members
      MEMBERS.dup
    end

    # @param request_method [Symbol]
    # @yield [request] for block customization, if block given
    # @yieldparam request [Request]
    # @return [Request]
    #: (Symbol request_method) ?{ (instance) -> void } -> instance
    def self.create(request_method, &block)
      new(request_method).tap do |request|
        yield(request) if block_given?
      end
    end

    # Replace params, preserving the existing hash type.
    #
    # @param hash [Hash] new params
    # @return [void]
    #: (Hash[String | Symbol, untyped] hash) -> void
    def params=(hash)
      current = params #: Utils::ParamsHash?
      if current
        params.replace hash
      else
        @params = hash
      end
    end

    # Replace request headers, preserving the existing hash type.
    #
    # @param hash [Hash] new headers
    # @return [void]
    #: (Hash[String | Symbol, untyped] hash) -> void
    def headers=(hash)
      current = headers #: Utils::Headers?
      if current
        headers.replace hash
      else
        @headers = hash
      end
    end

    # Update path and params.
    #
    # @param path [URI, String]
    # @param params [Hash, nil]
    # @return [void]
    #: ((String | URI::Generic) path, ?Hash[String | Symbol, untyped]? params) -> void
    def url(path, params = nil)
      # A duck check on purpose (a custom URI parser returns other classes than
      # URI::Generic), which Sorbet cannot narrow on, so the path is untyped here.
      location = path #: untyped
      if location.respond_to? :query
        if (query = location.query)
          location = location.dup
          location.query = nil
        end
      else
        anchor_index = location.index('#')
        location = location.slice(0, anchor_index) unless anchor_index.nil?
        location, query = location.split('?', 2)
      end
      self.path = location
      self.params.merge_query query, options.params_encoder
      self.params.update(params) if params
    end

    # @param key [String, Symbol] key to look up in headers
    # @return [Object, nil] value of the given header name
    #: (String | Symbol key) -> untyped
    def [](key)
      headers[key]
    end

    # @param key [String, Symbol] key of header to write
    # @param value [Object] value of header
    # @return [void]
    #: (String | Symbol key, untyped value) -> void
    def []=(key, value)
      headers[key] = value
    end

    # Marshal serialization support.
    #
    # @return [Hash] the hash ready to be serialized in Marshal.
    #: -> Hash[Symbol, untyped]
    def marshal_dump
      {
        http_method: http_method,
        body: body,
        headers: headers,
        path: path,
        params: params,
        options: options
      }
    end

    # Marshal serialization support.
    # Restores the instance variables according to the +serialised+.
    # @param serialised [Hash] the serialised object.
    # @return [void]
    #: (Hash[Symbol, untyped] serialised) -> void
    def marshal_load(serialised)
      self.http_method = serialised[:http_method]
      self.body = serialised[:body]
      self.headers = serialised[:headers]
      self.path = serialised[:path]
      self.params = serialised[:params]
      self.options = serialised[:options]
    end

    # @param connection [Connection]
    # @return [Env] the Env for this Request
    #: (Connection connection) -> Env
    def to_env(connection)
      Env.for_request(self, connection.build_exclusive_url(path, params), connection)
    end

    # Compares every attribute, like the Struct that +Request+ used to be.
    # +options+ is compared with +==+ too, which is identity for the options
    # classes.
    #
    # @param other [Object]
    # @return [Boolean] true if +other+ is a Request with equal attributes
    #: (Object other) -> bool
    def ==(other)
      other.instance_of?(self.class) && attributes == other.attributes
    end

    # @param other [Object]
    # @return [Boolean] true if +other+ is a Request with +eql?+ attributes
    #: (Object other) -> bool
    def eql?(other)
      other.instance_of?(self.class) && attributes.eql?(other.attributes)
    end

    # @return [Integer] a hash code that matches {#eql?}
    #: -> Integer
    def hash
      [self.class, attributes].hash
    end

    # Every attribute and its value, +nil+ included, like +to_h+ of the Struct
    # that +Request+ used to be. It is not deprecated: a {Request} has no
    # +to_hash+ to replace it.
    #
    # @yield [key, value] optional, returns the pair to use, like +Hash#to_h+
    # @return [Hash] a Hash with symbol keys
    #: ?{ (Symbol, untyped) -> [untyped, untyped] } -> Hash[untyped, untyped]
    def to_h(&block)
      hash = MEMBERS.to_h { |key| [key, public_send(key)] }
      block ? hash.to_h(&block) : hash
    end

    protected

    # @return [Array] the value of each attribute, in the order of {MEMBERS}
    #: -> Array[untyped]
    def attributes
      [http_method, path, params, headers, body, options]
    end
  end
end

require 'faraday/request/authorization'
require 'faraday/request/instrumentation'
require 'faraday/request/json'
require 'faraday/request/url_encoded'
