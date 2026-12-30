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
        if @sort_params && params.size > 1
          params = params.map do |key, value|
            key = key.name if key.is_a?(Symbol)
            [key, value]
          end
          params.sort!
        end
      end

      buffer = +''
      params.each do |key, value|
        key = key.name if key.is_a?(Symbol)
        encoded_key = escape(key)
        case value
        when nil
          buffer << encoded_key << '&'
        when Array
          buffer << encoded_key << '=&' if value.empty?
          value.each { |sub_value| buffer << encoded_key << '=' << escape(sub_value) << '&' }
        else
          buffer << encoded_key << '=' << escape(value) << '&'
        end
      end
      buffer.chop!
      buffer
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

      accu = {} #: Hash[String, untyped]
      pos = 0
      len = query.length

      while pos < len
        amp = query.index('&', pos)
        pair_end = amp || len
        if pair_end > pos
          eq = query.index('=', pos)
          if eq && eq < pair_end
            raw_key = query[pos, eq - pos] #: as String
            raw_val = query[eq + 1, pair_end - eq - 1] #: as String
            raw_val = raw_val.tr('+', ' ') if raw_val.include?('+')
            key = unescape(raw_key)
            val = unescape(raw_val) #: untyped
          else
            raw_key = query[pos, pair_end - pos] #: as String
            key = unescape(raw_key)
            val = true #: untyped
          end

          existing = accu[key]
          if existing.is_a?(Array)
            existing << val
          elsif existing
            accu[key] = [existing, val]
          else
            accu[key] = val
          end
        end

        break unless amp

        pos = amp + 1
      end

      accu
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
