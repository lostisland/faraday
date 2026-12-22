# frozen_string_literal: true

module YardRbsComments
  # Converts RBS types (as parsed by the rbs gem) into YARD's type notation, for the type lists
  # of `@param`, `@return`, `@yield`... tags: `String?` is `String, nil`,
  # `Hash[String | Symbol, untyped]` is `Hash{String, Symbol => Object}`.
  module YardTypes
    # What +Array+ and +Hash+ of any object are written as, for #normalize.
    ANY_COLLECTIONS = { 'Array<Object>' => 'Array', 'Hash{Symbol => Object}' => 'Hash' }.freeze

    # Generic classes whose type argument YARD has no notation for.
    WITHOUT_ARGUMENTS = %w[Class Module Proc].freeze

    module_function

    # @param type [RBS::Types::t]
    # @param instance [String] the type that `self` and `instance` stand for: the class of the method
    #   (RBS `self` is the type of the receiver, which docs would read as the receiver itself)
    # @return [Array<String>] the types of a YARD type list: any of them
    def list(type, instance = 'self')
      case type
      when RBS::Types::Optional then [*list(type.type, instance), 'nil'].uniq
      when RBS::Types::Union then type.types.flat_map { |member| list(member, instance) }.uniq
      else [one(type, instance)]
      end
    end

    # @param type [RBS::Types::t]
    # @param instance [String] the type that `self` and `instance` stand for
    # @return [String] one YARD type; a union is written with `|`, as YARD reads it in a list
    def one(type, instance = 'self')
      case type
      when RBS::Types::Optional, RBS::Types::Union then list(type, instance).join(' | ')
      when RBS::Types::ClassInstance then class_instance(type)
      when RBS::Types::ClassSingleton then "Class<#{name(type)}>"
      when RBS::Types::Tuple then "Array(#{type.types.map { |member| one(member, instance) }.join(', ')})"
      when RBS::Types::Record then record(type)
      when RBS::Types::Intersection then type.types.map { |member| one(member, instance) }.join(' & ')
      when RBS::Types::Proc then 'Proc'
      when RBS::Types::Bases::Self, RBS::Types::Bases::Instance then instance
      else base(type)
      end
    end

    # @param type [RBS::Types::t]
    # @return [String]
    def base(type)
      case type
      when RBS::Types::Bases::Any, RBS::Types::Bases::Top then 'Object'
      when RBS::Types::Bases::Bool then 'Boolean'
      else type.to_s.delete_prefix('::')
      end
    end

    # @param type [RBS::Types::t]
    # @return [Boolean] whether the type is or includes `untyped`, `Object` or `BasicObject`,
    #   such as `untyped?`: any object, where a YARD type may say more (`#to_hash`)
    def any_object?(type)
      case type
      when RBS::Types::Optional then any_object?(type.type)
      when RBS::Types::Union then type.types.any? { |member| any_object?(member) }
      when RBS::Types::ClassInstance then type.args.empty? && %w[Object BasicObject].include?(name(type))
      else type.is_a?(RBS::Types::Bases::Any) || type.is_a?(RBS::Types::Bases::Top)
      end
    end

    # @param written [Array<String>] the types of a tag, where the signature accepts any object
    # @param types [Array<String>] the types of the signature, as #list gives them
    # @return [Boolean] whether the tag says no more than the signature, see #normalize
    def same_as_any_object?(written, types)
      normalize(written) == normalize(types)
    end

    # @param types [Array<String>, nil] a YARD type list
    # @return [Array<String>, nil] the list without what +Object+ already says: without +nil+ next
    #   to +Object+, +Array+ for +Array<Object>+ and +Hash+ for +Hash{Symbol => Object}+, sorted
    def normalize(types)
      return types unless types

      types = types.map { |type| ANY_COLLECTIONS.fetch(type, type) }
      (types.include?('Object') ? types - ['nil'] : types).sort
    end

    # @param type [RBS::Types::ClassInstance]
    # @return [String]
    def class_instance(type)
      name = name(type)
      return name if type.args.empty? || WITHOUT_ARGUMENTS.include?(name)

      args = type.args.map { |arg| list(arg).join(', ') }
      name == 'Hash' && args.size == 2 ? "Hash{#{args[0]} => #{args[1]}}" : "#{name}<#{args.join(', ')}>"
    end

    # @param type [RBS::Types::Record]
    # @return [String]
    def record(type)
      values = type.all_fields.values.flat_map { |(value, _required)| list(value) }.uniq
      values.empty? ? 'Hash' : "Hash{Symbol => #{values.join(', ')}}"
    end

    # @param type [RBS::Types::ClassInstance, RBS::Types::ClassSingleton]
    # @return [String] the name as written, without a leading `::`
    def name(type)
      type.name.to_s.delete_prefix('::')
    end
  end
end
