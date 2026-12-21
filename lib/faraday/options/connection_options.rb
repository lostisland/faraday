# typed: strict
# frozen_string_literal: true

module Faraday
  # ConnectionOptions contains the configurable properties for a Faraday
  # connection object.
  #
  # The +request+, +ssl+ and +proxy+ values are coerced by {.from}, {#update}
  # and {#merge}. +false+ means "not set" for these members, like the legacy
  # Struct did: {.from}, {#update} and {#merge} skip it and keep the current
  # value. The writers keep the assigned value as it is.
  #
  # The +request+, +ssl+ and +builder_class+ readers assign a default when no
  # value is set, so {#to_hash} always includes them.
  class ConnectionOptions < BaseOptions
    MEMBERS = %i[
      request proxy ssl builder url parallel_manager params headers builder_class
    ].freeze

    COERCIONS = {
      request: RequestOptions,
      proxy: ProxyOptions,
      ssl: SSLOptions
    }.freeze #: Hash[Symbol, untyped]

    # @return [ProxyOptions, nil] proxy options for the connection. {.from},
    #   {#update} and {#merge} coerce the value to {ProxyOptions}, the +proxy=+
    #   writer does not.
    #: ProxyOptions?
    attr_reader :proxy

    # This writer is not +attr_writer+, because Sorbet gives the instance
    # variable of an +attr_reader+ and an +attr_writer+ the same type, and the
    # writer takes more than the reader returns.

    # @param value [ProxyOptions, String, URI::Generic, Hash, nil] anything that
    #   {ProxyOptions.from} accepts, which is what {Connection} calls on it
    #: ((ProxyOptions | String | URI::Generic | Hash[untyped, untyped])? value) -> void
    def proxy=(value) # rubocop:disable Style/TrivialAccessors
      # The variable holds what the writer takes, which is wider than the reader's type.
      @proxy = value #: untyped
    end

    # @return [Object, nil] the middleware stack builder for the connection, a
    #   {RackBuilder} or an instance of a custom class
    #: untyped
    attr_accessor :builder

    # @return [String, URI::Generic, nil] the base URL for the connection
    #: (String | URI::Generic)?
    attr_accessor :url

    # @return [Object, nil] manager used when the connection runs in parallel mode
    #: untyped
    attr_accessor :parallel_manager

    # @return [Hash, nil] default query parameters for the connection
    #: Hash[untyped, untyped]?
    attr_accessor :params

    # @return [Hash, nil] default headers for the connection
    #: Hash[untyped, untyped]?
    attr_accessor :headers

    #: RequestOptions?
    attr_writer :request

    #: SSLOptions?
    attr_writer :ssl

    #: Class[untyped]?
    attr_writer :builder_class

    # @return [RequestOptions] default request options for the connection.
    #   A new instance is assigned when none is set.
    #: -> RequestOptions
    def request
      @request ||= RequestOptions.new
    end

    # @return [SSLOptions] SSL options for the connection.
    #   A new instance is assigned when none is set.
    #: -> SSLOptions
    def ssl
      @ssl ||= SSLOptions.new
    end

    # @return [Class] the class used to build the middleware stack.
    #   {RackBuilder} is assigned when none is set.
    #: -> Class[untyped]
    def builder_class
      @builder_class ||= RackBuilder
    end

    # Builds a new middleware stack with {#builder_class}.
    #
    # @param block [Proc, nil] the block passed to the builder
    # @return [Object] a {RackBuilder}, or an instance of a custom {#builder_class}
    #: (Proc? block) -> untyped
    def new_builder(block)
      builder_class.new(&block) # steep:ignore BlockTypeMismatch
    end

    private

    # Skips +false+ for the coerced members, see the class documentation.
    #: (Symbol key, untyped value) -> void
    def write(key, value)
      super unless value == false && COERCIONS.key?(key)
    end
  end
end
