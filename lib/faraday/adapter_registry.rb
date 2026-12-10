# typed: strict
# frozen_string_literal: true

require 'monitor'

module Faraday
  # AdapterRegistry registers adapter class names so they can be looked up by a
  # String or Symbol name.
  class AdapterRegistry
    #: -> void
    def initialize
      @lock = Monitor.new #: Monitor
      @constants = {} #: Hash[(String | Symbol), untyped]
    end

    # Looks up a registered class by name. A name that was not registered is
    # resolved with +Object.const_get+ and then registered.
    #
    # @param name [String, Symbol] the name the class was registered with, or a constant name
    # @return [Object] what was registered under +name+ (a Class, for the middleware stack).
    #   It is untyped because anything can be registered, see {#set}.
    # @raise [NameError] if +name+ is not registered and is not a constant
    #: (String | Symbol name) -> untyped
    def get(name)
      klass = @lock.synchronize do
        @constants[name]
      end
      return klass if klass

      Object.const_get(name).tap { |c| set(c, name) }
    end

    # Registers +klass+ under +name+.
    #
    # @param klass [Object] what to register, a Class for the middleware stack
    # @param name [String, Symbol, nil] the name to register it under, +klass.to_s+ by default
    # @return [Object] +klass+
    #: (untyped klass, ?(String | Symbol)? name) -> untyped
    def set(klass, name = nil)
      name ||= klass.to_s
      @lock.synchronize do
        @constants[name] = klass
      end
    end
  end
end
