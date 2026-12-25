# typed: true
# frozen_string_literal: true

module Faraday
  # Sub-module for encoding parameters into query-string.
  #
  # @requires_ancestor: Kernel
  module EncodeMethods
    # @param params [nil, Array, #to_hash] parameters to be encoded
    #
    # @return the encoded params, nil if +params+ is nil
    #
    # @raise [TypeError] if params can not be converted to a Hash
    #: (untyped params) -> String?
    def encode(params)
      return nil if params.nil?

      unless params.is_a?(Array)
        unless params.respond_to?(:to_hash)
          raise TypeError, "Can't convert #{params.class} into Hash."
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
      params.each do |parent, value|
        parent = parent.name if parent.is_a?(Symbol)
        # +escape+ comes from the extending module, which Sorbet cannot see; +__send__+ also reaches a private one.
        encoded_parent = __send__(:escape, parent)
        pair = encode_pair(encoded_parent, value)
        next if pair.empty?

        buffer << '&' unless buffer.empty?
        buffer << pair
      end
      buffer
    end

    protected

    #: (String parent, untyped value) -> String
    def encode_pair(parent, value)
      if value.is_a?(Hash)
        encode_hash(parent, value)
      elsif value.is_a?(Array)
        encode_array(parent, value)
      elsif value.nil?
        parent
      else
        # +escape+ comes from the extending module, which Sorbet cannot see; +__send__+ also reaches a private one.
        encoded_value = __send__(:escape, value)
        "#{parent}=#{encoded_value}"
      end
    end

    #: (String parent, Hash[untyped, untyped] value) -> String
    def encode_hash(parent, value)
      return '' if value.empty?

      buffer = +''
      if value.size == 1
        value.each do |key, val|
          next if val.is_a?(Hash) && val.empty?

          # +escape+ comes from the extending module, which Sorbet cannot see; +__send__+ also reaches a private one.
          new_parent = "#{parent}%5B#{__send__(:escape, key)}%5D"
          pair = encode_pair(new_parent, val)
          buffer << pair unless pair.empty?
        end
      else
        # +escape+ comes from the extending module, which Sorbet cannot see; +__send__+ also reaches a private one.
        entries = value.map { |key, val| [__send__(:escape, key), val] }
        entries.sort!

        entries.each do |key, val|
          next if val.is_a?(Hash) && val.empty?

          new_parent = "#{parent}%5B#{key}%5D"
          pair = encode_pair(new_parent, val)
          next if pair.empty?

          buffer << '&' unless buffer.empty?
          buffer << pair
        end
      end
      buffer
    end

    #: (String parent, Array[untyped] value) -> String
    def encode_array(parent, value)
      return "#{parent}%5B%5D" if value.empty?

      buffer = +''
      if @array_indices
        value.each_with_index do |val, index|
          next if val.is_a?(Hash) && val.empty?

          pair = encode_pair("#{parent}%5B#{index}%5D", val)
          next if pair.empty?

          buffer << '&' unless buffer.empty?
          buffer << pair
        end
      else
        new_parent = "#{parent}%5B%5D"
        value.each do |val|
          next if val.is_a?(Hash) && val.empty?

          pair = encode_pair(new_parent, val)
          next if pair.empty?

          buffer << '&' unless buffer.empty?
          buffer << pair
        end
      end
      buffer
    end
  end

  # Sub-module for decoding query-string into parameters.
  #
  # @requires_ancestor: Kernel
  module DecodeMethods
    #
    # @return the decoded params, nil if +query+ is nil
    #
    # @raise [TypeError] if the nesting is incorrect
    #: (String? query) -> Hash[String, untyped]?
    def decode(query)
      return nil if query.nil?

      params = {}
      has_nested = false #: bool
      pos = 0
      len = query.length

      while pos < len
        amp = query.index('&', pos)
        pair_end = amp || len
        if pair_end > pos
          eq = query.index('=', pos)
          if eq && eq < pair_end
            raw_val = query[eq + 1, pair_end - eq - 1] #: as String
            raw_val = raw_val.tr('+', ' ') if raw_val.include?('+')
            # +unescape+ comes from the extending module; +__send__+ reaches a private one.
            key = __send__(:unescape, query[pos, eq - pos])
            value = __send__(:unescape, raw_val)
          else
            key = __send__(:unescape, query[pos, pair_end - pos])
            value = nil
          end

          if key.match?(/[\[\]]/)
            has_nested = true
            decode_pair(key, value, params)
          elsif !key.empty?
            validate_params_depth!(1)
            params[key] = value
          end
        end

        break unless amp

        pos = amp + 1
      end

      has_nested ? dehash(params, 0) : params
    end

    protected

    SUBKEYS_REGEX = /[^\[\]]+(?:\]?\[\])?/

    #: (String key, String? value, untyped context) -> void
    def decode_pair(key, value, context)
      # SUBKEYS_REGEX has no capture group, so scan returns strings only.
      subkeys = key.scan(SUBKEYS_REGEX) #: as Array[String]
      subkeys_len = subkeys.length
      validate_params_depth!(subkeys_len)

      # Sorbet fixes the type of a variable assigned in a loop to the type it has before the loop.
      current = context #: untyped
      i = 0
      while i < subkeys_len
        subkey = subkeys[i] #: as String
        current = array_entry(current, subkeys[i..]) if current.is_a?(Array)
        is_array = subkey.end_with?('[]')
        if is_array
          subkey = subkey.end_with?('][]') ? subkey.delete_suffix('][]') : subkey.delete_suffix('[]')
        end
        last_subkey = i == subkeys_len - 1

        current = prepare_context(current, subkey, is_array, last_subkey)
        add_to_context(is_array, current, value, subkey) if last_subkey
        i += 1
      end
    end

    #: (untyped context, String subkey, untyped is_array, bool last_subkey) -> untyped
    def prepare_context(context, subkey, is_array, last_subkey)
      if !last_subkey || is_array
        context = new_context(subkey, is_array, context)
      end
      context
    end

    #: (String subkey, untyped is_array, untyped context) -> untyped
    def new_context(subkey, is_array, context)
      value_type = is_array ? Array : Hash
      if context[subkey] && !context[subkey].is_a?(value_type)
        raise TypeError, "expected #{value_type.name} " \
                         "(got #{context[subkey].class.name}) for param `#{subkey}'"
      end

      context[subkey] ||= value_type.new # steep:ignore NoMethod
    end

    # Returns the hash in the array that the remaining subkeys go into.
    # Like Rack::Utils.parse_nested_query, this is the last element of the
    # array if it is a hash that does not yet hold the full path of the
    # remaining subkeys. Otherwise the subkeys start a new hash.
    #: (Array[untyped] array, untyped subkeys) -> Hash[String, untyped]
    def array_entry(array, subkeys)
      array << {} unless array.last.is_a?(Hash) && !key_path?(array.last, subkeys)
      array.last
    end

    # A path that goes through an array never matches, because the array
    # takes one more value instead, as in Rack.
    #: (untyped hash, Array[String] subkeys) -> bool
    def key_path?(hash, subkeys)
      return false if subkeys.any? { |subkey| subkey.end_with?('[]') }

      # Sorbet fixes the type of a variable assigned in a block to the type it has before the block.
      current = hash #: untyped
      subkeys.all? do |subkey|
        found = current.is_a?(Hash) && current.key?(subkey)
        current = current[subkey] if found
        found
      end
    end

    #: (untyped is_array, untyped context, String? value, String subkey) -> void
    def add_to_context(is_array, context, value, subkey)
      is_array ? context << value : context[subkey] = value
    end

    #: (Integer depth) -> void
    def validate_params_depth!(depth)
      return unless @param_depth_limit && depth > @param_depth_limit

      raise Faraday::Error, "exceeded nested parameter depth limit of #{@param_depth_limit}"
    end

    # Internal: convert a nested hash with purely numeric keys into an array.
    # FIXME: this is not compatible with Rack::Utils.parse_nested_query
    # @!visibility private
    #: (Hash[String, untyped] hash, Integer depth) -> untyped
    def dehash(hash, depth)
      hash.each do |key, value|
        hash[key] = dehash(value, depth + 1) if value.is_a?(Hash)
      end

      if depth.positive? && !hash.empty? && hash.each_key.all? { |k| k.match?(/^\d+$/) }
        hash.sort_by { |key, _| key.to_i }.map!(&:last)
      else
        hash
      end
    end
  end

  # This is the default encoder for Faraday requests.
  # Using this encoder, parameters will be encoded respecting their structure,
  # so you can send objects such as Arrays or Hashes as parameters
  # for your requests.
  module NestedParamsEncoder
    class << self
      #: bool?
      attr_accessor :sort_params

      #: bool?
      attr_accessor :array_indices

      #: Integer?
      attr_accessor :param_depth_limit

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

    # Useful default for OAuth and caching.
    @sort_params = true
    @array_indices = false
    @param_depth_limit = 100

    extend ParamsEncoder
    extend EncodeMethods
    extend DecodeMethods
  end
end

# This file stays at +typed: true+. EncodeMethods and DecodeMethods read +@sort_params+,
# +@array_indices+ and +@param_depth_limit+, which belong to the module that extends them
# (NestedParamsEncoder, or a user's own encoder). Sorbet cannot declare an instance variable
# of an object it does not know (error 6002). The ways around it change the code only to
# please the type checker: a method in the mixins that exists to declare the variables, or
# +instance_variable_get+ in place of each read.
