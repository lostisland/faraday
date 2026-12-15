# typed: strict
# frozen_string_literal: true

module Faraday
  # The part of the Struct-style API of the legacy {Options} that adapters and
  # middleware still use on the {BaseOptions} subclasses converted from it
  # ({ProxyOptions}, {RequestOptions}, {SSLOptions}), e.g.
  # +env[:request][:proxy][:uri]+, +env[:ssl].fetch(:verify, true)+,
  # +ssl.key?(:verify_hostname)+ or +conn.options[:timeout] = 5+.
  #
  # Official adapters support every Faraday 2.x, so it is kept for the whole
  # 2.x series. Reads and writes go through the public accessors of the members.
  #
  # @deprecated Slated for removal in Faraday 3.0, use the accessors of the
  #   options instead. There is no runtime warning yet.
  #
  # It must not be used by new options classes.
  #
  # @api private
  # @requires_ancestor: Faraday::BaseOptions
  module StructCompat
    # @param key [Symbol, String] a member
    # @return [Object] the value of the member
    # @raise [NameError] if +key+ is not a member
    #: (Symbol | String key) -> untyped
    def [](key)
      public_send(member_for(key))
    end

    # Sets a member, like +conn.options[:timeout] = 5+ or
    # +conn.ssl[:verify] = false+. The value is coerced like {BaseOptions#update}
    # does (e.g. a +proxy+ Hash or String becomes {ProxyOptions}), but +nil+ is
    # assigned instead of skipped, like the legacy Struct.
    #
    # @param key [Symbol, String] a member
    # @param value [Object] the new value
    # @raise [NameError] if +key+ is not a member
    #: (Symbol | String key, untyped value) -> void
    def []=(key, value)
      member = member_for(key)
      public_send(:"#{member}=", value.nil? ? nil : coerce(member, value))
    end

    # Returns the value of a member. A member that is not set (+nil+) is set to
    # the default, or to the block value, and that value is returned.
    #
    # @param key [Symbol, String] a member
    # @param args [Array] the optional default value
    # @yield [key] the default value, if the member is not set and +args+ is empty
    # @return [Object] the value of the member
    # @raise [KeyError] if the member is not set and there is no default
    #: (Symbol | String key, *untyped args) ?{ (Symbol | String key) -> untyped } -> untyped
    def fetch(key, *args, &block)
      # @requires_ancestor covers the instance methods only, so Sorbet does not
      # know that +self.class+ has +member_names+.
      # @type var klass: singleton(Faraday::BaseOptions)
      klass = self.class #: as singleton(Faraday::BaseOptions)
      unless klass.member_names.include?(key.to_sym) && !public_send(key).nil?
        key_setter = :"#{key}="
        if !args.empty?
          public_send(key_setter, args.first)
        elsif block_given?
          public_send(key_setter, yield(key))
        else
          raise KeyError, "key not found: #{key.inspect}"
        end
      end
      public_send(key)
    end

    # @param key [Symbol] any key, e.g. +ssl.key?(:client_cert_passwd)+
    # @return [Boolean] true if +key+ is a member and it is set
    #: (untyped key) -> bool
    def key?(key)
      # @type var klass: singleton(Faraday::BaseOptions)
      klass = self.class #: as singleton(Faraday::BaseOptions)
      klass.member_names.include?(key) && !public_send(key).nil?
    end

    private

    #: (Symbol | String key) -> Symbol
    def member_for(key)
      member = key.to_sym
      # @type var klass: singleton(Faraday::BaseOptions)
      klass = self.class #: as singleton(Faraday::BaseOptions)
      return member if klass.member_names.include?(member)

      raise NameError.new("no member '#{key}' in struct", member, receiver: self) # steep:ignore ArgumentTypeMismatch
    end
  end
end
