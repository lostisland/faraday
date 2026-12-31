# typed: strict
# frozen_string_literal: true

require 'uri'
require 'faraday/utils/headers'
require 'faraday/utils/params_hash'

module Faraday
  # Utils contains various static helper methods.
  # @requires_ancestor: Kernel
  module Utils
    # The methods are instance methods of the module, and the module extends itself, so that
    # +Faraday::Utils.escape+ and the others carry their signature to users: Tapioca exports the
    # copies that +module_function+ makes without one.
    extend self # rubocop:disable Style/ModuleFunction

    # @param params [nil, Array, #to_hash] parameters to be encoded
    # @return the query string, nil if +params+ is nil
    #: (untyped params) -> String?
    def build_query(params)
      FlatParamsEncoder.encode(params)
    end

    # @param params [nil, Array, #to_hash] parameters to be encoded
    # @return the query string, nil if +params+ is nil
    #: (untyped params) -> String?
    def build_nested_query(params)
      NestedParamsEncoder.encode(params)
    end

    # Sorts the pairs by key only, because two values may not be comparable.
    # Numeric keys sort as numbers. As soon as one key is not numeric all of
    # them sort as strings, so that the order never depends on the input order.
    #
    # @api private
    # @param params the +[key, value]+ pairs to sort
    # @return the sorted pairs
    #: (Array[untyped] params) -> Array[untyped]
    def sort_params_by_key(params)
      numeric = params.all? { |key, _value| key.is_a?(Numeric) }
      params.sort_by { |key, _value| numeric ? key : key.to_s }
    end

    #: -> String
    def default_space_encoding # steep:ignore MethodBodyTypeMismatch
      @default_space_encoding ||= '+' #: String?
    end

    class << self
      #: String?
      attr_writer :default_space_encoding
    end

    ESCAPE_RE = /[^a-zA-Z0-9 .~_-]/

    # CGI.escape works on raw bytes: it matches ESCAPE_RE only where no multibyte character
    # hides an ASCII byte (Shift_JIS 'ア' is "\x83A"), unlike ESCAPE_RE it doesn't raise on
    # invalid bytes, and it returns String subclasses (SafeBuffer) as is when nothing is escaped.
    CGI_ESCAPE_ENCODINGS = [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].freeze #: Array[Encoding]
    private_constant :CGI_ESCAPE_ENCODINGS

    #: (Object str) -> String
    def escape(str)
      str = str.to_s
      if str.instance_of?(String) && CGI_ESCAPE_ENCODINGS.include?(str.encoding) && str.valid_encoding?
        escaped = CGI.escape(str)
        default_space_encoding == '+' ? escaped : escaped.gsub('+', default_space_encoding)
      else
        str.gsub(ESCAPE_RE) do |match|
          "%#{match.unpack('H2' * match.bytesize).join('%').upcase}"
        end.gsub(' ', default_space_encoding)
      end
    end

    #: (Object str) -> String
    def unescape(str)
      CGI.unescape str.to_s
    end

    DEFAULT_SEP = /[&;] */n

    # Adapted from Rack
    #
    # @param query the query string to parse
    # @return the parsed params, nil if +query+ is nil
    #: (String? query) -> Hash[String, untyped]?
    def parse_query(query)
      FlatParamsEncoder.decode(query)
    end

    # @param query the query string to parse
    # @return the parsed params, nil if +query+ is nil
    #: (String? query) -> Hash[String, untyped]?
    def parse_nested_query(query)
      NestedParamsEncoder.decode(query)
    end

    # @return the encoder used when a request does not set its own
    #: -> (ParamsEncoder & Object)
    def default_params_encoder
      @default_params_encoder ||= NestedParamsEncoder #: untyped
    end

    #: (Object login, Object pass) -> String
    def basic_header_from(login, pass)
      value = ["#{login}:#{pass}"].pack('m') # Base64 encoding
      value.delete!("\n")
      "Basic #{value}"
    end

    class << self
      # Any object with +encode+ and +decode+: it does not have to be a {ParamsEncoder}.
      # @return [#encode, #decode]
      #: untyped
      attr_writer :default_params_encoder
    end

    # Normalize URI() behavior across Ruby versions
    #
    # url - A String or URI.
    #
    # Returns a parsed URI.
    #: (untyped url) -> untyped
    def URI(url) # rubocop:disable Naming/MethodName
      if url.respond_to?(:host)
        url
      elsif url.respond_to?(:to_str)
        default_uri_parser.call(url)
      else
        raise ArgumentError, 'bad argument (expected URI object or URI string)'
      end
    end

    #: -> untyped
    def default_uri_parser
      @default_uri_parser ||= Kernel.method(:URI) #: untyped
    end

    #: (untyped parser) -> void
    def default_uri_parser=(parser)
      @default_uri_parser = if parser.respond_to?(:call) || parser.nil?
                              parser
                            else
                              parser.method(:parse)
                            end
    end

    # Receives a String or URI and returns just
    # the path with the query string sorted.
    #: (untyped url) -> String
    def normalize_path(url)
      url = URI(url)
      (url.path.start_with?('/') ? url.path : "/#{url.path}") +
        (url.query ? "?#{sort_query_params(url.query)}" : '')
    end

    # Recursive hash update
    #
    # Hash and {OptionsLike} values of +target+ are merged with Hash values of
    # +hash+, anything else is replaced. A {BaseOptions} target merges itself.
    #
    # @param target [Hash, Options, BaseOptions] the object to update
    # @param hash [Hash] the values to merge in
    # @return [Hash, Options, BaseOptions] +target+
    #: (untyped target, untyped hash) -> untyped
    def deep_merge!(target, hash)
      return target.merge!(hash) if target.is_a?(BaseOptions)

      hash.each do |key, value|
        target_value = target[key]
        mergeable = value.is_a?(Hash) && (target_value.is_a?(Hash) || target_value.is_a?(OptionsLike))
        target[key] = mergeable ? deep_merge(target_value, value) : value
      end
      target
    end

    # Deep duplication of values
    #
    # Hashes, Arrays and {OptionsLike} objects are duplicated recursively, any
    # other object is returned as it is.
    #
    # @param value the value to duplicate
    # @return a deep copy of the value
    #: (untyped value) -> untyped
    def deep_dup(value)
      case value
      when Hash
        value.dup.transform_values! { |v| deep_dup(v) }
      when Array
        value.map { |v| deep_dup(v) }
      when OptionsLike
        value.deep_dup
      else
        value
      end
    end

    # Recursive hash merge, see {deep_merge!}. Does not modify +source+.
    #
    # A {BaseOptions} +source+ is deeply duplicated, so the result shares no
    # nested objects with it. Other sources are duplicated shallowly.
    #: (untyped source, untyped hash) -> untyped
    def deep_merge(source, hash)
      source.is_a?(BaseOptions) ? source.merge(hash) : deep_merge!(source.dup, hash)
    end

    #: (String query) -> String
    def sort_query_params(query)
      # Only by name: the order of params with the same name is significant.
      query.split('&').each_with_index.sort_by { |pair, index| [pair[/\A[^=]*/].to_s, index] }.map(&:first).join('&')
    end
  end
end
