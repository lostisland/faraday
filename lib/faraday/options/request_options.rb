# typed: true
# frozen_string_literal: true

module Faraday
  # RequestOptions contains the configurable properties for a Faraday request.
  class RequestOptions < BaseOptions
    include StructCompat

    MEMBERS = %i[
      params_encoder proxy bind timeout open_timeout read_timeout write_timeout
      boundary oauth context on_data
    ].freeze

    # A falsy proxy means no proxy, like the legacy +[]=+ did.
    COERCIONS = { proxy: ->(value) { value ? ProxyOptions.from(value) : nil } }.freeze

    # @return [Object] the params encoder used to serialize the request params
    #   (a class or module with +encode+ and +decode+)
    #: untyped
    attr_accessor :params_encoder

    # @return [ProxyOptions, nil] proxy options for this request. {.from},
    #   {#update} and {#merge} coerce the value to {ProxyOptions} (+nil+ if it
    #   is falsy), the +proxy=+ writer does not.
    #: ProxyOptions?
    attr_accessor :proxy

    # @return [Hash{Symbol => Object}, nil] the local host and port to bind the
    #   connection to (+:host+ and +:port+)
    #: Hash[Symbol, untyped]?
    attr_accessor :bind

    # @return [Integer, Float, nil] time limit for the entire request (in seconds)
    #: (Integer | Float)?
    attr_accessor :timeout

    # @return [Integer, Float, nil] time limit for just the connection phase (in seconds)
    #: (Integer | Float)?
    attr_accessor :open_timeout

    # @return [Integer, Float, nil] time limit for the first response byte received from
    #   the server (in seconds)
    #: (Integer | Float)?
    attr_accessor :read_timeout

    # @return [Integer, Float, nil] time limit for the client to send the request to the
    #   server (in seconds)
    #: (Integer | Float)?
    attr_accessor :write_timeout

    # @return [String, nil] the boundary used for multipart request bodies
    #: String?
    attr_accessor :boundary

    # @return [Hash, nil] OAuth options used by the OAuth middleware
    #: Hash[untyped, untyped]?
    attr_accessor :oauth

    # @return [Hash, nil] free-form storage carried alongside the request
    #: Hash[untyped, untyped]?
    attr_accessor :context

    # @return [Proc, nil] callback invoked with each chunk when streaming the response
    #: Proc?
    attr_accessor :on_data

    # @return [Boolean] true if +on_data+ is a Proc
    #: -> bool
    def stream_response?
      on_data.is_a?(Proc)
    end
  end
end
