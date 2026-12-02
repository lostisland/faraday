# typed: true
# frozen_string_literal: true

module Faraday
  module Utils
    # A hash with stringified keys.
    class ParamsHash < Hash
      # Builds a ParamsHash like Hash.[], converting the keys to strings.
      #
      # @return [ParamsHash]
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

      alias store []=

      # Sorbet cannot read a signature for a method that forwards its arguments with +...+,
      # so this one stays untyped.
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
      def slice(*keys)
        keys.map! { |key| convert_key(key) }
        super
      end

      #: (*Object keys) -> Hash[String, untyped]
      def except(*keys)
        keys.map! { |key| convert_key(key) }
        super
      end

      # Like Hash#delete, this takes an optional block that is called with the converted key
      # when it is missing. Sorbet cannot forward an optional block to the overloads of
      # Hash#delete, so this one stays untyped.
      def delete(key)
        super(convert_key(key))
      end

      #: (Object key) -> bool
      def include?(key)
        super(convert_key(key))
      end

      alias has_key? include?
      alias member? include?
      alias key? include?

      #: (untyped params) -> self
      def update(params)
        params.each do |key, value|
          self[key] = value
        end
        self
      end
      alias merge! update

      #: (untyped params) -> self
      def merge(params)
        dup.update(params)
      end

      #: (untyped other) -> self
      def replace(other)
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
