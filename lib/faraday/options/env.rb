# typed: strict
# frozen_string_literal: true

module Faraday
  # Env holds the state of one request and its response while it goes through
  # the middleware stack.
  #
  # Middleware reads and writes it with the accessors or with {#[]} and
  # {#[]=}. Keys that are not members are kept as custom members, see
  # {#custom_members}.
  #
  # The +body+ key means the request body until the response has a status,
  # and the response body after that, see {#body}. {#[]}, {#[]=} and
  # {#delete} accept it as the Symbol +:body+ only, like the legacy Struct:
  # the String +'body'+ is a custom member there. {.new}, {.from}, {#update},
  # {#merge} and {#merge!} accept both.
  #
  # {.new}, {.from}, {#update}, {#merge} and {#merge!} coerce +request+ to
  # {RequestOptions}, +ssl+ to {SSLOptions}, and +request_headers+ and
  # +response_headers+ to {Utils::Headers}. +false+ means "not set" for these
  # members: they skip it and keep the current value. They store a copy of
  # other Hash values, and {#merge} and {#merge!} replace them instead of
  # merging them. The writers and {#[]=} keep the assigned value as it is.
  class Env < BaseOptions
    # Not used by Faraday any more: kept for code that reopens this class and calls +def_delegator+.
    extend Forwardable

    MEMBERS = %i[
      method request_body url request request_headers ssl parallel_manager
      params response response_headers status reason_phrase response_body
    ].freeze

    COERCIONS = {
      request: RequestOptions,
      request_headers: Utils::Headers,
      response_headers: Utils::Headers,
      ssl: SSLOptions
    }.freeze #: Hash[Symbol, untyped]

    # The names are public API, so they keep the CamelCase of the legacy Struct.
    ContentLength = 'Content-Length' # rubocop:disable Naming/ConstantName
    # Statuses of responses that never have a body.
    StatusesWithoutBody = Set.new([204, 304]) #: Set[Integer]
    # Statuses that {#success?} takes as a success.
    SuccessfulStatuses = (200..299) #: Range[Integer] # rubocop:disable Naming/ConstantName

    # A Set of HTTP verbs that typically send a body.
    MethodsWithBodies = Set.new(Faraday::METHODS_WITH_BODY.map(&:to_sym)) #: Set[Symbol]

    # The writers of +method+, +url+, +request+ and +ssl+ are written with +def+
    # to keep their parameter typed. In +typed: strict+ the instance variable
    # must be declared, and it is declared +untyped+ because it is +nil+ on an
    # Env built by hand while the reader is not nilable. An +attr_writer+ would
    # take that type and accept any value.

    # @return [Symbol] HTTP method (+:get+, +:post+). Set by the connection, +nil+
    #   on an Env that was built by hand.
    #: Symbol
    attr_reader :method

    # @param value [Symbol] HTTP method
    #: (Symbol value) -> void
    def method=(value) # rubocop:disable Style/TrivialAccessors
      @method = value #: untyped
    end

    # @return [Object] the request body: a String, a Hash that middleware
    #   eventually converts to a String, or any other object that a middleware
    #   or the adapter understands (an IO, a multipart body, ...)
    #: untyped
    attr_accessor :request_body

    # @return [URI::Generic] URI instance for the current request. Set by the
    #   connection, +nil+ on an Env that was built by hand.
    #: URI::Generic
    attr_reader :url

    # @param value [URI::Generic] URI instance for the current request
    #: (URI::Generic value) -> void
    def url=(value) # rubocop:disable Style/TrivialAccessors
      @url = value #: untyped
    end

    # @return [RequestOptions] options for configuring the request. Set by the
    #   connection, +nil+ on an Env that was built by hand.
    #: RequestOptions
    attr_reader :request

    # @param value [RequestOptions] options for configuring the request
    #: (RequestOptions value) -> void
    def request=(value) # rubocop:disable Style/TrivialAccessors
      @request = value #: untyped
    end

    # @return [Utils::Headers] HTTP headers to be sent to the server. Set by the
    #   connection, +nil+ on an Env that was built by hand.
    #: Utils::Headers
    attr_reader :request_headers

    # This writer is not +attr_writer+, because Sorbet gives the instance
    # variable of an +attr_reader+ and an +attr_writer+ the same type, and the
    # writer takes more than the reader returns.

    # @param value [Hash] usually a {Utils::Headers}, a plain Hash is stored as it is
    #: (Hash[untyped, untyped] value) -> void
    def request_headers=(value) # rubocop:disable Style/TrivialAccessors
      @request_headers = value #: untyped
    end

    # @return [SSLOptions] options for configuring SSL requests. Set by the
    #   connection, +nil+ on an Env that was built by hand.
    #: SSLOptions
    attr_reader :ssl

    # @param value [SSLOptions] options for configuring SSL requests
    #: (SSLOptions value) -> void
    def ssl=(value) # rubocop:disable Style/TrivialAccessors
      @ssl = value #: untyped
    end

    # @return [Object, nil] set if the connection is in parallel mode
    #: untyped
    attr_accessor :parallel_manager

    # @return [Hash, nil] the request params
    #: Hash[untyped, untyped]?
    attr_accessor :params

    # @return [Response, nil] the response, once the adapter has made one
    #: Response?
    attr_accessor :response

    # @return [Utils::Headers, nil] HTTP headers from the server, once the
    #   adapter has made the response
    #: Utils::Headers?
    attr_reader :response_headers

    # This writer is not +attr_writer+, because Sorbet gives the instance
    # variable of an +attr_reader+ and an +attr_writer+ the same type, and the
    # writer takes more than the reader returns.

    # @param value [Hash, nil] usually a {Utils::Headers}, a plain Hash is stored as it is
    #: (Hash[untyped, untyped]? value) -> void
    def response_headers=(value) # rubocop:disable Style/TrivialAccessors
      @response_headers = value #: untyped
    end

    # @return [Integer, nil] HTTP response status code, once the adapter has
    #   made the response
    #: Integer?
    attr_accessor :status

    # @return [String, nil] the reason phrase of the response status
    #: String?
    attr_accessor :reason_phrase

    # @return [Object, nil] the response body, a String until a middleware parses it
    #: untyped
    attr_accessor :response_body

    # @return [Faraday::ParamsEncoder, nil] the params encoder of the request options
    #: -> (ParamsEncoder & Object)?
    def params_encoder
      request.params_encoder
    end

    # Builds a new Env from a Hash or from another Env.
    #
    # A copy of an Env gets new {RequestOptions}, {SSLOptions}, headers and
    # Hash values, and the same custom members. Other values, such as the
    # bodies and the URL, are shared with the original.
    #
    # @param value [nil, Hash, Env] the values of the new Env
    # @return [Env]
    #: (untyped value) -> instance
    def self.from(value)
      return super unless value.is_a?(Env)

      env = new(value.to_hash)
      env.custom_members.update(value.custom_members)
      env
    end

    # Builds the Env of a request. The request options, the request headers
    # and the SSL options of the connection are used as they are, not copied.
    #
    # @param request [Request]
    # @param url [URI] the full URL of the request
    # @param connection [Connection]
    # @return [Env]
    # @api private
    #: (Request request, URI::Generic url, Connection connection) -> instance
    def self.for_request(request, url, connection)
      env = new
      env.method = request.http_method
      env.request_body = request.body
      env.url = url
      env.request = request.options
      env.request_headers = request.headers
      env.ssl = connection.ssl
      env.parallel_manager = connection.parallel_manager
      env
    end

    # @param key [Object] a member, +:body+ or a custom member
    # @return [Object] the value, or +nil+ if a custom member is not set
    #: (untyped key) -> untyped
    def [](key)
      member = member_for(key)
      member ? public_send(member) : custom_members[key]
    end

    # @param key [Object] a member, +:body+ or a custom member
    # @param value [Object] the value, which is not coerced
    #: (untyped key, untyped value) -> void
    def []=(key, value)
      member = member_for(key)
      if member
        writer = self.class.member_writers[member] #: as !nil
        public_send(writer, value)
      else
        custom_members[key] = value
      end
    end

    # Unsets a member or removes a custom member.
    #
    # @param key [Object] a member, +:body+ or a custom member
    # @return [Object] the value before the deletion
    #: (untyped key) -> untyped
    def delete(key)
      member = member_for(key)
      return custom_members.delete(key) unless member

      value = public_send(member)
      writer = self.class.member_writers[member] #: as !nil
      public_send(writer, nil)
      value
    end

    # Reads +key+, then calls +dig+ on the value with the other keys.
    #
    # @example
    #   env.dig(:response_headers, 'Content-Type')
    #: (untyped key, *untyped keys) -> untyped
    def dig(key, *keys)
      value = self[key]
      keys.empty? || value.nil? ? value : value.dig(*keys)
    end

    # @return [Symbol] +:response_body+ if the response has a status,
    #   +:request_body+ otherwise
    #: -> Symbol
    def current_body
      status ? :response_body : :request_body
    end

    # @return [Object] the request body, or the response body once the
    #   response has a status
    #: -> untyped
    def body
      self[:body]
    end

    # Sets the request body, or the response body once the response has a
    # status.
    #: (untyped value) -> void
    def body=(value)
      self[:body] = value
    end

    # @return [Boolean] true if status is in the set of {SuccessfulStatuses}.
    #: -> bool
    def success?
      SuccessfulStatuses.include?(status)
    end

    # @return [Boolean] true if there's no body yet, and the method is in the
    #   set of {MethodsWithBodies}.
    #: -> bool
    def needs_body?
      body ? false : MethodsWithBodies.include?(method)
    end

    # Sets the body to the empty string.
    #: -> void
    def clear_body
      self.body = +''
    end

    # @return [Boolean] true if the status isn't in the set of
    #   {StatusesWithoutBody}, or if there is no status yet.
    #: -> bool
    def parse_body?
      status = self.status
      status.nil? || !StatusesWithoutBody.include?(status)
    end

    # @return [Boolean] true if there is a parallel_manager
    #: -> bool
    def parallel?
      !!parallel_manager
    end

    # @return [Boolean] true if the request options have an +on_data+ callback
    #: -> bool
    def stream_response?
      request.stream_response?
    end

    # Calls the +on_data+ callback of the request options with each chunk
    # that the block yields, and once with an empty chunk if there is none.
    #
    # @yield [chunk_handler] the block that reads the response
    # @return [Object] the value of the block
    #: () { (?) -> untyped } -> untyped
    def stream_response(&block)
      # +on_data+ is read for each use, as the callback can change while streaming.
      size = 0
      yielded = false #: bool
      block_result = block.call do |chunk| # steep:ignore InsufficientPositionalArguments, UnexpectedBlockGiven
        if chunk.bytesize.positive? || size.positive?
          yielded = true
          size += chunk.bytesize
          # @type var handler: Proc
          handler = request.on_data #: as !nil
          handler.call(chunk, size, self)
        end
      end
      unless yielded
        # @type var handler: Proc
        handler = request.on_data #: as !nil
        handler.call(+'', 0, self)
      end
      block_result
    end

    # The values of the keys that are not members, set with {#[]=}.
    #
    # @return [Hash]
    #: -> Hash[untyped, untyped]
    def custom_members # steep:ignore MethodBodyTypeMismatch
      @custom_members ||= {} #: Hash[untyped, untyped]?
    end

    # Members only, nested options objects stay objects, like the legacy
    # Struct. Custom members are not included.
    #
    # @return [Hash]
    # @override
    #: -> Hash[Symbol, untyped]
    def to_hash
      MEMBERS.each_with_object({}) do |key, hash|
        value = public_send(key)
        hash[key] = value unless value.nil?
      end
    end

    # Like {#merge}, but changes the receiver. Only the coerced members are
    # deep-merged, other values are replaced, like the legacy Struct did.
    #
    # @param obj [Hash, #to_hash] the values to merge
    # @return [Env] self
    #: (untyped obj) -> self
    def merge!(obj)
      each_option(obj) do |key, value|
        write(key, COERCIONS.key?(key) ? merge_value(public_send(key), value) : value)
      end
      self
    end

    # @return [String] the set members and the custom members, like the
    #   legacy Struct
    #: -> String
    def inspect
      attrs = [nil] #: Array[String?]
      MEMBERS.each do |member|
        if (value = public_send(member))
          attrs << "@#{member}=#{value.inspect}"
        end
      end
      attrs << "@custom=#{custom_members.inspect}" unless custom_members.empty?
      %(#<#{self.class}#{attrs.join(' ')}>)
    end

    private

    # Returns the member for +key+, +nil+ for a custom member. The +:body+
    # key is the current body.
    #: (untyped key) -> Symbol?
    def member_for(key)
      return current_body if key == :body
      return unless key.is_a?(Symbol) || key.is_a?(String)

      member = key.to_sym
      member if MEMBERS.include?(member)
    end

    # Accepts the +body+ key, see {#current_body}. The current body is read
    # for each key, so a +status+ before +body+ makes it the response body.
    #: (untyped obj) { (Symbol key, untyped value) -> void } -> void
    def each_option(obj, &block)
      obj = obj.to_hash if obj.respond_to?(:to_hash)
      obj.each do |key, value|
        if key.to_s == 'body'
          yield current_body, value unless value.nil?
        else
          super({ key => value }, &block)
        end
      end
    end

    # Copies the custom members too, see {BaseOptions#deep_dup}.
    #: -> void
    def deep_copy_members
      super
      @custom_members = Utils.deep_dup(@custom_members) if @custom_members
    end

    # Skips +false+ for the coerced members and copies other Hash values, see
    # the class documentation.
    #: (Symbol key, untyped value) -> void
    def write(key, value)
      return if value == false && COERCIONS.key?(key)

      super(key, value.is_a?(Hash) && !COERCIONS.key?(key) ? value.dup : value)
    end
  end
end
