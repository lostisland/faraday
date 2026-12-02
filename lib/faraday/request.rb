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

    class << self
      # The attribute names, like +members+ of the Struct that +Request+ used to be.
      #
      # @deprecated Slated for removal in Faraday 3.0, use +MEMBERS+ instead.
      #   There is no runtime warning yet.
      # @return [Array<Symbol>] a new Array, so the caller can change it
      def members
        MEMBERS.dup
      end
    end

    # @return [Symbol] the HTTP method of the Request
    attr_accessor :http_method

    # @return [URI, String] the path
    attr_accessor :path

    # @return [Hash] query parameters
    attr_reader :params

    # @return [Faraday::Utils::Headers] headers
    attr_reader :headers

    # @return [String] body
    attr_accessor :body

    # @return [RequestOptions] options
    attr_accessor :options

    # All arguments are optional, like the positional arguments of a Struct.
    #
    # @param http_method [Symbol, nil]
    # @param path [URI, String, nil]
    # @param params [Hash, nil]
    # @param headers [Hash, nil]
    # @param body [String, nil]
    # @param options [RequestOptions, nil]
    def initialize(http_method = nil, path = nil, params = nil, headers = nil, body = nil, options = nil) # rubocop:disable Metrics/ParameterLists
      @http_method = http_method
      @path = path
      @params = params
      @headers = headers
      @body = body
      @options = options
    end

    # @param request_method [String]
    # @yield [request] for block customization, if block given
    # @yieldparam request [Request]
    # @return [Request]
    def self.create(request_method, &block)
      new(request_method).tap do |request|
        yield(request) if block_given?
      end
    end

    # Replace params, preserving the existing hash type.
    #
    # @param hash [Hash] new params
    def params=(hash)
      if params
        params.replace hash
      else
        @params = hash
      end
    end

    # Replace request headers, preserving the existing hash type.
    #
    # @param hash [Hash] new headers
    def headers=(hash)
      if headers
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
    def url(path, params = nil)
      if path.respond_to? :query
        if (query = path.query)
          path = path.dup
          path.query = nil
        end
      else
        anchor_index = path.index('#')
        path = path.slice(0, anchor_index) unless anchor_index.nil?
        path, query = path.split('?', 2)
      end
      self.path = path
      self.params.merge_query query, options.params_encoder
      self.params.update(params) if params
    end

    # @param key [Object] key to look up in headers
    # @return [Object] value of the given header name
    def [](key)
      headers[key]
    end

    # @param key [Object] key of header to write
    # @param value [Object] value of header
    def []=(key, value)
      headers[key] = value
    end

    # Marshal serialization support.
    #
    # @return [Hash] the hash ready to be serialized in Marshal.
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
    def marshal_load(serialised)
      self.http_method = serialised[:http_method]
      self.body = serialised[:body]
      self.headers = serialised[:headers]
      self.path = serialised[:path]
      self.params = serialised[:params]
      self.options = serialised[:options]
    end

    # @return [Env] the Env for this Request
    def to_env(connection)
      Env.for_request(self, connection.build_exclusive_url(path, params), connection)
    end

    # Compares every attribute, like the Struct that +Request+ used to be.
    # +options+ is compared with +==+ too, which is identity for the options
    # classes.
    #
    # @param other [Object]
    # @return [Boolean] true if +other+ is a Request with equal attributes
    def ==(other)
      other.instance_of?(self.class) && attributes == other.attributes
    end

    # @param other [Object]
    # @return [Boolean] true if +other+ is a Request with +eql?+ attributes
    def eql?(other)
      other.instance_of?(self.class) && attributes.eql?(other.attributes)
    end

    # @return [Integer] a hash code that matches {#eql?}
    def hash
      [self.class, attributes].hash
    end

    # Every attribute and its value, +nil+ included, like +to_h+ of the Struct
    # that +Request+ used to be.
    #
    # @deprecated Slated for removal in Faraday 3.0. There is no runtime
    #   warning yet.
    # @yield [key, value] optional, returns the pair to use, like +Hash#to_h+
    # @return [Hash] a Hash with symbol keys
    def to_h(&block)
      hash = MEMBERS.to_h { |key| [key, public_send(key)] }
      block ? hash.to_h(&block) : hash
    end

    protected

    # @return [Array] the value of each attribute, in the order of {MEMBERS}
    def attributes
      [http_method, path, params, headers, body, options]
    end
  end
end

require 'faraday/request/authorization'
require 'faraday/request/instrumentation'
require 'faraday/request/json'
require 'faraday/request/url_encoded'
