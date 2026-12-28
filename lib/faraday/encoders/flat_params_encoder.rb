# typed: strict
# frozen_string_literal: true

module Faraday
  # FlatParamsEncoder manages URI params as a flat hash. Any Array values repeat
  # the parameter multiple times.
  module FlatParamsEncoder
    extend ParamsEncoder

    class << self
      # Not used by Faraday any more: kept for code that reopens this module and calls +def_delegator+.
      extend Forwardable

      # @return +str+ escaped by {Faraday::Utils.escape}
      #: (Object str) -> String
      def escape(str)
        Faraday::Utils.escape(str)
      end

      # @return +str+ unescaped by {Faraday::Utils.unescape}
      #: (Object str) -> String
      def unescape(str)
        Faraday::Utils.unescape(str)
      end
    end

    # Encode converts the given param into a URI querystring. Keys and values
    # will converted to strings and appropriately escaped for the URI.
    #
    # @param params [nil, Array, #to_hash] query arguments to convert.
    #
    # @example
    #
    #   encode({a: %w[one two three], b: true, c: "C"})
    #   # => 'a=one&a=two&a=three&b=true&c=C'
    #
    # @return the URI querystring (without the leading '?'),
    #   nil if +params+ is nil
    #
    # @raise [TypeError] if params can not be converted to a Hash
    #: (untyped params) -> String?
    def self.encode(params)
      return nil if params.nil?

      unless params.is_a?(Array)
        unless params.respond_to?(:to_hash)
          raise TypeError,
                "Can't convert #{params.class} into Hash."
        end
        params = params.to_hash
        params = params.map do |key, value|
          key = key.to_s if key.is_a?(Symbol)
          [key, value]
        end

        # Only to be used for non-Array inputs. Arrays should preserve order.
        # Sort by key only: comparing the pairs would compare values when two keys
        # are equal (e.g. :a and 'a') and raise for incomparable values, and keys
        # of different types (e.g. 1 and 'b') are not comparable with each other.
        if @sort_params
          params.sort! { |(key_a, _), (key_b, _)| (key_a <=> key_b) || (key_a.to_s <=> key_b.to_s) }
        end
      end

      # The params have form [['key1', 'value1'], ['key2', 'value2']].
      buffer = +''
      params.each do |key, value|
        encoded_key = escape(key)
        if value.nil?
          buffer << "#{encoded_key}&"
        elsif value.is_a?(Array)
          if value.empty?
            buffer << "#{encoded_key}=&"
          else
            value.each do |sub_value|
              encoded_value = escape(sub_value)
              buffer << "#{encoded_key}=#{encoded_value}&"
            end
          end
        else
          encoded_value = escape(value)
          buffer << "#{encoded_key}=#{encoded_value}&"
        end
      end
      buffer.chop
    end

    # Decode converts the given URI querystring into a hash.
    #
    # @param query query arguments to parse.
    #
    # @example
    #
    #   decode('a=one&a=two&a=three&b=true&c=C')
    #   # => {"a"=>["one", "two", "three"], "b"=>"true", "c"=>"C"}
    #
    # @return parsed keys and value strings from the querystring,
    #   nil if +query+ is nil
    #: (String? query) -> Hash[String, untyped]?
    def self.decode(query)
      return nil if query.nil?

      empty_accumulator = {}

      split_query = query.split('&').filter_map do |pair|
        pair.split('=', 2) unless pair.empty?
      end #: Array[Array[untyped]]
      split_query.each_with_object(empty_accumulator.dup) do |pair, accu|
        # @type var accu: Hash[String, untyped]
        pair[0] = unescape(pair[0])
        pair[1] = true if pair[1].nil?
        if pair[1].respond_to?(:to_str)
          pair[1] = unescape(pair[1].to_str.tr('+', ' '))
        end
        if accu[pair[0]].is_a?(Array)
          accu[pair[0]] << pair[1]
        elsif accu[pair[0]]
          accu[pair[0]] = [accu[pair[0]], pair[1]]
        else
          accu[pair[0]] = pair[1]
        end
      end
    end

    class << self
      # @return whether the params are sorted by name when encoded
      #: bool?
      attr_accessor :sort_params
    end

    # Useful default for OAuth and caching.
    @sort_params = true
  end
end
