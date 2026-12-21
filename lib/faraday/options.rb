# typed: true
# frozen_string_literal: true

module Faraday
  # Subclasses Struct with some special helpers for converting from a Hash to
  # a Struct.
  class Options < Struct
    include OptionsLike

    # Public
    #: (untyped value) -> instance
    def self.from(value)
      value ? new.update(value) : new
    end

    # Public
    # @yield [key, value] each member and its value
    #: ?{ (Symbol key, untyped value) -> void } -> untyped
    def each(&block)
      return to_enum(:each) unless block_given?

      members.each do |key|
        yield(key.to_sym, send(key))
      end
    end

    # Public
    #: (untyped obj) -> self
    def update(obj)
      obj.each do |key, value|
        sub_options = self.class.options_for(key)
        if sub_options
          new_value = sub_options.from(value) if value
        elsif value.is_a?(Hash)
          new_value = value.dup
        else
          new_value = value
        end

        send(:"#{key}=", new_value) unless new_value.nil?
      end
      self
    end

    # Public
    #: (untyped key) -> untyped
    def delete(key)
      value = send(key)
      send(:"#{key}=", nil)
      value
    end

    # Public
    #: -> untyped
    def clear
      members.each { |member| delete(member) }
    end

    # Public
    #: (untyped other) -> self
    def merge!(other)
      other.each do |key, other_value|
        self_value = send(key)
        sub_options = self.class.options_for(key)
        new_value = if self_value && sub_options && other_value
                      self_value.merge(other_value)
                    else
                      other_value
                    end
        send(:"#{key}=", new_value) unless new_value.nil?
      end
      self
    end

    # Public
    #: (untyped other) -> self
    def merge(other)
      dup.merge!(other)
    end

    # Public
    # @override
    #: -> self
    def deep_dup # steep:ignore MethodBodyTypeMismatch
      self.class.from(self)
    end

    # Public
    # @yield [key] the default value, if the member is not set and no default is given
    #: (Symbol | String key, *untyped args) ?{ (Symbol | String key) -> untyped } -> untyped
    def fetch(key, *args, &block)
      unless members.include?(key.to_sym) && !send(key).nil?
        key_setter = "#{key}="
        if !args.empty?
          send(key_setter, args.first)
        elsif block_given?
          send(key_setter, yield(key))
        else
          raise self.class.fetch_error_class, "key not found: #{key.inspect}"
        end
      end
      send(key)
    end

    # Public
    #: (*untyped keys) -> Array[untyped]
    def values_at(*keys)
      keys.map { |key| send(key) }
    end

    # Public
    #: -> Array[Symbol]
    def keys
      members.reject { |member| send(member).nil? }
    end

    # Public
    #: -> bool
    def empty?
      keys.empty?
    end

    # Public
    #: ?{ (Symbol key) -> void } -> untyped
    def each_key(&block)
      return to_enum(:each_key) unless block

      keys.each(&block)
    end

    # Public
    #: (untyped key) -> bool
    def key?(key)
      keys.include?(key)
    end

    # Public
    #: (untyped key) -> bool
    def has_key?(key) # rubocop:disable Naming/PredicatePrefix
      key?(key)
    end

    # Public
    #: ?{ (untyped value) -> void } -> untyped
    def each_value(&block)
      return to_enum(:each_value) unless block

      values.each(&block)
    end

    # Public
    #: (untyped value) -> bool
    def value?(value)
      values.include?(value)
    end

    # Public
    #: (untyped value) -> bool
    def has_value?(value) # rubocop:disable Naming/PredicatePrefix
      value?(value)
    end

    # Public
    # @override
    #: -> Hash[Symbol, untyped]
    def to_hash
      hash = {}
      members.each do |key|
        value = send(key)
        hash[key.to_sym] = value unless value.nil?
      end
      hash
    end

    # Internal
    #: -> String
    def inspect
      values = []
      members.each do |member|
        value = send(member)
        values << "#{member}=#{value.inspect}" if value
      end
      values = values.empty? ? '(empty)' : values.join(', ')

      %(#<#{self.class} #{values}>)
    end

    # Internal
    #: (Hash[untyped, untyped] mapping) -> Hash[untyped, untyped]
    def self.options(mapping)
      attribute_options.update(mapping)
    end

    # Internal
    #: (untyped key) -> untyped
    def self.options_for(key)
      attribute_options[key]
    end

    # Internal
    #: -> Hash[untyped, untyped]
    def self.attribute_options
      @attribute_options ||= {}
    end

    # Defines a reader for +key+ that assigns the block value when the member
    # is not set.
    #
    # @deprecated Slated for removal in Faraday 3.0. Faraday's own options
    #   classes no longer use it: subclass {BaseOptions} and write the reader,
    #   like {ConnectionOptions#ssl}. There is no runtime warning.
    # @param key [Symbol, String] the member
    # @yield the default value, evaluated on the instance
    #: (Symbol | String key) ?{ () -> untyped } -> untyped
    def self.memoized(key, &block)
      unless block
        raise ArgumentError, '#memoized must be called with a block'
      end

      memoized_attributes[key.to_sym] = block
      class_eval <<-RUBY, __FILE__, __LINE__ + 1
        remove_method(key) if method_defined?(key, false)
        def #{key}() self[:#{key}]; end
      RUBY
    end

    #: -> Hash[Symbol, untyped]
    def self.memoized_attributes
      @memoized_attributes ||= {}
    end

    #: (Symbol | String key) -> untyped
    def [](key)
      key = key.to_sym
      if (method = self.class.memoized_attributes[key])
        value = super
        value.nil? ? (self[key] = instance_eval(&method)) : value
      else
        super
      end
    end

    #: -> Set[Symbol]
    def symbolized_key_set
      Set.new(keys.map(&:to_sym))
    end

    #: (singleton(Faraday::Options) subclass) -> void
    def self.inherited(subclass)
      super
      subclass.attribute_options.update(attribute_options)
      subclass.memoized_attributes.update(memoized_attributes)
    end

    #: -> singleton(IndexError)
    def self.fetch_error_class
      @fetch_error_class ||= if Object.const_defined?(:KeyError)
                               ::KeyError
                             else
                               ::IndexError
                             end
    end
  end
end

require 'faraday/options/request_options'
require 'faraday/options/ssl_options'
require 'faraday/options/proxy_options'
require 'faraday/options/connection_options'
require 'faraday/options/env'

# Not typed: strict: Options is a subclass of Struct, so strict mode wants its type member (Elem)
# re-declared (error 5036), which would make the class generic for users.
