# typed: strict
# frozen_string_literal: true

module Faraday
  # ProxyOptions contains the configurable properties for the proxy
  # configuration used when making an HTTP request.
  #
  # {.from} also accepts a proxy URL (a String, with +http://+ assumed when it
  # has no scheme) or a URI.
  #
  # @example
  #   ProxyOptions.from('http://user:pass@proxy.example.org:8080')
  #   ProxyOptions.new(uri: 'http://proxy.example.org', user: 'user')
  class ProxyOptions < BaseOptions
    include StructCompat
    # Not used by Faraday any more: kept for code that reopens this class and calls +def_delegator+.
    extend Forwardable

    MEMBERS = %i[uri user password].freeze
    # How the value given for a member is converted when it is set.
    COERCIONS = { uri: ->(value) { Utils.URI(value) } }.freeze #: Hash[Symbol, untyped]

    # @return the proxy server URI. {.from}, {#update} and {#merge}
    #   coerce a String to a URI, the +uri=+ writer does not.
    #: URI::Generic?
    attr_accessor :uri

    # Sets the proxy server username, see {#user}.
    #: String?
    attr_writer :user

    # Sets the proxy server password, see {#password}.
    #: String?
    attr_writer :password

    # The readers below return a part of the {#uri}, and +nil+ when there is no uri (a
    # ProxyOptions built from an empty String or without a +:uri+), like {#user} and {#password}.
    # The writers need a uri to write to: without one they raise NoMethodError.

    # @return the scheme of the {#uri}, +nil+ when it has none or there is no uri
    #: -> String?
    def scheme
      uri&.scheme
    end

    # @param scheme the new scheme of the {#uri}
    # @raise [NoMethodError] when there is no uri
    #: (String? scheme) -> void
    def scheme=(scheme)
      # @type var proxy_uri: URI::Generic
      proxy_uri = uri #: as !nil
      proxy_uri.scheme = scheme
    end

    # @return the host of the {#uri}, +nil+ when it has none or there is no uri
    #: -> String?
    def host
      uri&.host
    end

    # @param host the new host of the {#uri}
    # @raise [NoMethodError] when there is no uri
    #: (String? host) -> void
    def host=(host)
      # @type var proxy_uri: URI::Generic
      proxy_uri = uri #: as !nil
      proxy_uri.host = host
    end

    # @return the port of the {#uri}, +nil+ when it has none or there is no uri
    #: -> Integer?
    def port
      uri&.port
    end

    # @param port the new port of the {#uri}
    # @raise [NoMethodError] when there is no uri
    #: ((Integer | String)? port) -> void
    def port=(port)
      # Untyped: Sorbet's signature of URI::Generic#port= only takes an Integer, URI also takes a String.
      proxy_uri = uri #: untyped
      proxy_uri.port = port
    end

    # @return the path of the {#uri}, +nil+ when it has none or there is no uri
    #: -> String?
    def path
      uri&.path
    end

    # @param path the new path of the {#uri}
    # @raise [NoMethodError] when there is no uri
    #: (String? path) -> void
    def path=(path)
      # @type var proxy_uri: URI::Generic
      proxy_uri = uri #: as !nil
      proxy_uri.path = path
    end

    class << self
      # Create new instance from a URL, URI, hash or existing instance.
      #
      # @param value [nil, String, URI, Hash, OptionsLike] the value to convert
      #: (untyped value) -> instance
      def from(value)
        case value
        when '', false
          new
        when String
          # URIs without a scheme should default to http (like 'example:123').
          # This fixes #1282 and prevents a silent failure in some adapters.
          value = "http://#{value}" unless value.include?('://')
          new(uri: value)
        when URI::Generic
          new(uri: value)
        else
          super
        end
      end
    end

    # @return the proxy server username, the unescaped user of the {#uri} unless set
    #: -> String?
    def user
      @user.nil? ? unescaped_uri_part(:user) : @user
    end

    # @return the proxy server password, the unescaped password of the {#uri} unless set
    #: -> String?
    def password
      @password.nil? ? unescaped_uri_part(:password) : @password
    end

    private

    # Copies the URI too, so mutating it through {#host=} or {#port=} on a copy
    # does not change the original, see {BaseOptions#deep_dup}.
    #: -> void
    def deep_copy_members
      super
      @uri = @uri.dup if @uri
    end

    #: (Symbol part) -> String?
    def unescaped_uri_part(part)
      value = uri&.public_send(part) #: String?
      value && URI::DEFAULT_PARSER.unescape(value) # steep:ignore DeprecatedReference
    end
  end
end
