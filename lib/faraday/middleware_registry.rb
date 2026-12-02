# typed: true
# frozen_string_literal: true

require 'monitor'

module Faraday
  # Adds the ability for other modules to register and lookup
  # middleware classes.
  #
  # @note It is meant to be +extend+ed into a class or module, which is why it
  #   requires +Module+ as an ancestor.
  # @requires_ancestor: Module
  module MiddlewareRegistry
    # The registered middleware, by key. A value is a middleware class, or the
    # name of one (a Symbol or String constant name) or a Proc that returns
    # one, which {#lookup_middleware} resolves on first use.
    #
    # @return [Hash{Symbol => Module, Symbol, String, Proc}]
    #: -> Hash[Symbol, (Module | Symbol | String | Proc)]
    def registered_middleware
      @registered_middleware ||= {} #: Hash[Symbol, (Module | Symbol | String | Proc)]?
    end

    # Register middleware class(es) on the current module.
    #
    # @param mappings [Hash{Symbol => Module, Symbol, String, Proc}] Middleware mappings from a lookup symbol
    #   to a middleware class, to its constant name or to a Proc that returns the class. The
    #   signature leaves them untyped, because Sorbet rejects a typed Hash splatted into typed
    #   keywords (+register_middleware(**mappings)+).
    # @return [void]
    #
    # @example Lookup by a constant
    #
    #   module Faraday
    #     class Whatever < Middleware
    #       # Middleware looked up by :foo returns Faraday::Whatever::Foo.
    #       register_middleware(foo: Whatever)
    #     end
    #   end
    #: (**untyped mappings) -> void
    def register_middleware(**mappings)
      middleware_mutex do
        registered_middleware.update(mappings)
      end
    end

    # Unregister a previously registered middleware class.
    #
    # @param key [Symbol] key for the registered middleware.
    # @return [Module, Symbol, String, Proc, nil] what was registered under +key+, if anything
    #: (Symbol key) -> (Module | Symbol | String | Proc)?
    def unregister_middleware(key)
      registered_middleware.delete(key)
    end

    # Lookup middleware class with a registered Symbol shortcut.
    #
    # @param key [Symbol] key for the registered middleware.
    # @return [Object] the middleware class, or whatever was registered, which has to respond to
    #   +new+ to be used. It is untyped, because Sorbet only knows that a class is a +Module+,
    #   which has no +new+ (+lookup_middleware(:net_http).new+ is a normal call).
    # @raise [Faraday::Error] if given key is not registered
    #
    # @example
    #
    #   module Faraday
    #     class Whatever < Middleware
    #       register_middleware(foo: Whatever)
    #     end
    #   end
    #
    #   Faraday::Middleware.lookup_middleware(:foo)
    #   # => Faraday::Whatever
    #: (Symbol key) -> untyped
    def lookup_middleware(key)
      load_middleware(key) ||
        raise(Faraday::Error, "#{key.inspect} is not registered on #{self}")
    end

    private

    #: () { () -> untyped } -> untyped
    def middleware_mutex(&block)
      @middleware_mutex ||= Monitor.new #: Monitor?
      @middleware_mutex.synchronize(&block)
    end

    # The result is untyped because +const_get+ and a Proc can return any object.
    #: (Symbol key) -> untyped
    def load_middleware(key)
      # The casts below: +registered_middleware+ has set +@registered_middleware+ by now, but
      # Sorbet types the variable as nilable.
      value = registered_middleware[key]
      case value
      when Module
        value
      when Symbol, String
        middleware_mutex do
          registry = @registered_middleware #: as !nil
          registry[key] = const_get(value)
        end
      when Proc
        middleware_mutex do
          registry = @registered_middleware #: as !nil
          registry[key] = value.call
        end
      end
    end
  end
end

# This file stays at +typed: true+. In +typed: strict+ Sorbet wants +Module[untyped]+ in the
# signatures of +registered_middleware+ and +unregister_middleware+ (error 5046). Tapioca exports
# that to users as +T::Module[T.untyped]+, which only Sorbet 0.6.12698 and later understand: with
# an older setup that Tapioca 0.17 allows, users would get these two methods without a signature.
# Everything else strict mode asks for is already declared below.
