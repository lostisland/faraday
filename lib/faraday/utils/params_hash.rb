# typed: true
# frozen_string_literal: true

module Faraday
  module Utils
    # A hash with stringified keys.
    #: [K = String, V = untyped]
    class ParamsHash < Hash
      # Builds a ParamsHash like Hash.[], converting the keys to strings.
      #: (*untyped args) -> instance
      def self.[](*args)
        new.update(super)
      end

      #: (Object key) -> untyped
      def [](key)
        super(convert_key(key))
      end

      #: (Object key, untyped value) -> untyped
      def []=(key, value)
        super(convert_key(key), value)
      end

      #: (Object key, untyped value) -> untyped
      def store(key, value)
        self.[]=(key, value)
      end

      # No comment signature: Sorbet cannot read one for a method that forwards its arguments
      # with +...+ (error 3552). The alternative, +fetch(key, *args, &block)+ with a bare +super+,
      # allocates one more Array per call, and this is a hot path. Users get the signature of
      # rbi/faraday.rbi.
      def fetch(key, ...)
        key = convert_key(key)
        super
      end

      #: (Object key, *untyped rest) -> untyped
      def dig(key, *rest)
        key = convert_key(key)
        super
      end

      #: (*Object keys) -> Array[untyped]
      def values_at(*keys)
        keys.map! { |key| convert_key(key) }
        super
      end

      #: (*Object keys) ?{ (String key) -> untyped } -> Array[untyped]
      def fetch_values(*keys, &block)
        keys.map! { |key| convert_key(key) }
        super
      end

      #: (*Object keys) -> Hash[String, untyped]
      def slice(*keys) # steep:ignore MethodBodyTypeMismatch
        keys.map! { |key| convert_key(key) }
        super
      end

      #: (*Object keys) -> Hash[String, untyped]
      def except(*keys)
        keys.map! { |key| convert_key(key) }
        super
      end

      # Like Hash#delete, this takes an optional block, which +super+ receives with the converted
      # key. It is not named in the call, because Sorbet rejects an explicit +&block+ there
      # (error 7002: the block is nilable, and the overloads of Hash#delete take a block).
      #: (Object key) ?{ (String key) -> untyped } -> untyped
      def delete(key, &_block)
        super(convert_key(key))
      end

      #: (Object key) -> bool
      def include?(key)
        super(convert_key(key))
      end

      #: (Object key) -> bool
      def has_key?(key) # rubocop:disable Naming/PredicatePrefix
        include?(key)
      end

      #: (Object key) -> bool
      def member?(key)
        include?(key)
      end

      #: (Object key) -> bool
      def key?(key)
        include?(key)
      end

      #: (*untyped params) ?{ (String key, untyped old_value, untyped new_value) -> untyped } -> self
      def update(*params, &block)
        params.each do |other|
          other.each do |key, value|
            key = convert_key(key)
            value = block.call(key, self[key], value) if block && key?(key)
            self[key] = value
          end
        end
        self
      end

      #: (*untyped params) ?{ (String key, untyped old_value, untyped new_value) -> untyped } -> self
      def merge!(*params, &block)
        update(*params, &block)
      end

      #: (*untyped params) ?{ (String key, untyped old_value, untyped new_value) -> untyped } -> self
      def merge(*params, &block)
        dup.update(*params, &block)
      end

      # As with Hash#replace, passing the receiver itself preserves its entries.
      #: (untyped other) -> self
      def replace(other)
        return super if equal?(other)

        clear
        update(other)
      end

      #: (String? query, ?untyped encoder) -> self
      def merge_query(query, encoder = nil)
        return self unless query && !query.empty?

        update((encoder || Utils.default_params_encoder).decode(query))
      end

      #: (?untyped encoder) -> String
      def to_query(encoder = nil)
        (encoder || Utils.default_params_encoder).encode(self)
      end

      private

      #: (Object key) -> String
      def convert_key(key)
        key.to_s
      end
    end
  end
end

# This file stays at +typed: true+. ParamsHash fixes the key and value types of Hash (+K+ and +V+),
# so users see String keys and still write +Faraday::Utils::ParamsHash+ without type arguments.
# +typed: strict+ asks for the third type member too (+Elem+, error 5036), and Tapioca 0.20.0
# writes a broken RBI for +Elem = [String, untyped]+. Its +fetch+ also forwards with +...+, so it
# cannot have a comment signature (error 3552), and strict mode requires one on every method
# (error 7017).
