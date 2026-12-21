# frozen_string_literal: true

module YardRbsComments
  # Gives the tags of a docstring the types of its signature, so that a type is written once,
  # in the signature: `@param url The base URL.` gets the type of `url`. A parameter, block or
  # return value that the signature types and the docstring doesn't document gets a tag with
  # no description.
  #
  # The types of the signature replace the types written in the tags, except `untyped` and
  # `Object`: Sorbet's RBS comments have no interfaces, so a tag may describe a duck type, such as
  # `@param params [Hash, #to_hash]`, where the signature accepts any object.
  class TypeTags
    # The tags that repeat a type of their signature, as `Faraday::Connection#get @param url`.
    # yard/check.rb reports them: the type belongs in the signature only.
    def self.duplicates
      @duplicates ||= []
    end

    # @param parser [YARD::DocstringParser] the parser of a docstring with one signature
    # @param signature [String] the signature, as written after `#:`
    def initialize(parser, signature)
      @parser = parser
      @signature = signature.gsub(/\s*\n\s*/, ' ')
    end

    # Adds the types of the signature to the tags of the parser.
    # @return [void]
    def apply
      method_type = parse(:parse_method_type)
      if method_type
        apply_method_type(method_type)
      elsif (type = parse(:parse_type))
        # The type of an attribute (`#: String` above `attr_reader`).
        set_types(:return, nil, type)
      end
    end

    private

    # @return [RBS::MethodType, RBS::Types::t, nil]
    def parse(method)
      RBS::Parser.public_send(method, @signature, require_eof: true)
    rescue RBS::ParsingError
      nil
    end

    def apply_method_type(method_type)
      function = method_type.type
      return unless function.is_a?(RBS::Types::Function)

      apply_parameters(function)
      apply_block(method_type.block) if method_type.block
      apply_return(function.return_type)
    end

    # The parameters of the signature, in its order, then the `@param` tags it doesn't name.
    def apply_parameters(function)
      names = parameters(function).map do |name, param, kind|
        set_types(:param, name, param.type, kind)
        name
      end
      params, others = tags.partition { |tag| tag.tag_name == 'param' }
      ordered = params.sort_by { |tag| names.index(tag.name) || names.size }
      @parser.tags = others + ordered
    end

    # @return [Array(String, RBS::Types::Function::Param, Symbol, nil)] each named parameter of the
    #   signature, and +:rest+ or +:rest_keywords+ for +*args+ and +**kwargs+
    def parameters(function)
      positionals = [*function.required_positionals, *function.optional_positionals,
                     *function.rest_positionals, *function.trailing_positionals]
      rest_positional = function.rest_positionals
      ruby_names = ruby_positional_names
      named = positionals.each_with_index.map do |param, index|
        [(param.name || ruby_names[index])&.to_s, param, (:rest if param.equal?(rest_positional))]
      end
      keywords = function.required_keywords.merge(function.optional_keywords).map { |name, param| [name.to_s, param] }
      rest = function.rest_keywords
      keywords << [(rest.name || ruby_rest_keywords_name)&.to_s, rest, :rest_keywords] if rest
      (named + keywords).select(&:first)
    end

    # @return [Array<String, nil>] the names of the positional parameters in the code
    def ruby_positional_names
      ruby_parameters.reject { |name| name.end_with?(':') || name.start_with?('**', '&') }
                     .map { |name| name.delete_prefix('*') }
    end

    # @return [String, nil]
    def ruby_rest_keywords_name
      ruby_parameters.find { |name| name.start_with?('**') }&.delete_prefix('**')
    end

    # @return [Array<String>] the parameters of the method in the code, such as `*args` or `key:`
    def ruby_parameters
      object = @parser.object
      object.respond_to?(:parameters) ? object.parameters.map { |(name, _default)| name.to_s } : []
    end

    # When the signature names the block parameters (`{ (Request request) -> void }`), `@yield`
    # lists their names and each gets a `@yieldparam` with its type, as YARD intends. Otherwise
    # `@yield` lists their types. `@yieldreturn` gives the type that the block returns, unless that
    # is `void` or any object.
    def apply_block(block)
      function = block.type
      return unless function.is_a?(RBS::Types::Function)

      params = [*function.required_positionals, *function.optional_positionals, *function.rest_positionals]
      named = params.any? && params.all?(&:name)
      apply_yield_types(params, named) if params.any? || tag(:yield)
      apply_yieldparams(params, named)
      return_type = function.return_type
      return if return_type.is_a?(RBS::Types::Bases::Void) || YardTypes.any_object?(return_type)

      set_types(:yieldreturn, nil, return_type)
    end

    # `@yield [request]` or `@yield [Request]`: one entry per block parameter.
    def apply_yield_types(params, named)
      existing = tag(:yield)
      types = params.map { |param| named ? param.name.to_s : YardTypes.one(param.type, instance_type) }
      if existing&.types&.any?
        return if !named && params.any? { |param| YardTypes.any_object?(param.type) }

        record_duplicate(:yield, nil)
      end
      existing ? existing.types = types : tags << YARD::Tags::Tag.new(:yield, '', types)
    end

    # The `@yieldparam` tags get the types of the parameters they name (or of the parameter at
    # their position), and a named parameter without a tag gets one.
    def apply_yieldparams(params, named)
      tags.select { |tag| tag.tag_name == 'yieldparam' }.each_with_index do |tag, index|
        param = params.find { |candidate| candidate.name&.to_s == tag.name } || params[index]
        set_types(:yieldparam, tag.name, param.type) if param
      end
      return unless named

      params.each do |param|
        name = param.name.to_s
        next if tag(:yieldparam, name)

        tags << YARD::Tags::Tag.new(:yieldparam, '', YardTypes.list(param.type, instance_type), name)
      end
    end

    # `initialize` returns its object: YARD documents that itself.
    def apply_return(type)
      return if @parser.object.respond_to?(:constructor?) && @parser.object.constructor?

      set_types(:return, nil, type)
    end

    # Gives the tag (with this name, for `@param`) the type, or adds one without description.
    # A tag keeps its own types where the signature accepts any object, if they say more than it:
    # `[Hash, #to_hash]` stays, `[Object, nil]` repeats `untyped`.
    #
    # @param type [RBS::Types::t]
    # @param kind [Symbol, nil] +:rest+ for +*args+ (an Array), +:rest_keywords+ for +**kwargs+ (a Hash)
    def set_types(tag_name, name, type, kind = nil)
      existing = tag(tag_name, name)
      written = existing&.types&.any?
      types = YardTypes.list(type, instance_type)
      types = ["Array<#{types.join(', ')}>"] if kind == :rest
      types = ["Hash{Symbol => #{types.join(', ')}}"] if kind == :rest_keywords
      if written && YardTypes.any_object?(type)
        record_duplicate(tag_name, name) if YardTypes.same_as_any_object?(existing.types, types)
        return
      end

      if existing
        record_duplicate(tag_name, name) if written
        existing.types = types
      else
        tags << YARD::Tags::Tag.new(tag_name, '', types, name)
      end
    end

    # @return [String] what `self` and `instance` mean in the signature: the class (or module) of the method
    def instance_type
      namespace = @parser.object&.namespace
      namespace.respond_to?(:root?) && !namespace.root? ? namespace.name.to_s : 'self'
    end

    def record_duplicate(tag_name, name)
      path = @parser.object ? @parser.object.path : '(unknown)'
      TypeTags.duplicates << [path, "@#{tag_name}", name].compact.join(' ')
    end

    # @return [YARD::Tags::Tag, nil]
    def tag(tag_name, name = nil)
      tags.find { |tag| tag.tag_name == tag_name.to_s && (name.nil? || tag.name == name) }
    end

    def tags
      @parser.tags
    end
  end
end
