# frozen_string_literal: true

module YardRbsComments
  # The signatures of sig/faraday.rbs, for the methods that cannot have a `#:` comment in lib/:
  # those that take `...`, whose signature is in rbi/faraday.rbi (see "Type Checking" in
  # .github/CONTRIBUTING.md). sig/faraday.rbs is generated from both, so the docs get the types of
  # those methods from it, and their comments give descriptions only, like the others.
  module SigFile
    PATH = File.expand_path('../../sig/faraday.rbs', __dir__)

    module_function

    # @param path [String] the path of a method in the docs, such as `Faraday::RackBuilder#use`
    # @return [String, nil] its signature, without the leading `::` of the type names, unless it
    #   has none or several (overloads, which `#:` comments cannot have either)
    def signature(path)
      signatures[path]
    end

    # @return [Hash{String => String}] the signature of each method with one, by path
    def signatures
      @signatures ||= File.exist?(PATH) ? read(File.read(PATH)) : {}
    end

    # @param source [String] RBS declarations
    # @return [Hash{String => String}]
    def read(source)
      _buffer, _directives, declarations = RBS::Parser.parse_signature(source)
      result = {}
      declarations.each { |declaration| collect(declaration, nil, result) }
      result
    end

    # Adds the methods of a class or module declaration, and of those nested in it, to result.
    # @return [void]
    def collect(declaration, namespace, result)
      return unless declaration.respond_to?(:members) && declaration.respond_to?(:name)

      name = declaration.name.to_s.delete_prefix('::')
      name = "#{namespace}::#{name}" if namespace && !declaration.name.absolute?
      declaration.members.each do |member|
        case member
        when RBS::AST::Members::MethodDefinition then add_method(member, name, result)
        else collect(member, name, result)
        end
      end
    end

    # @return [void]
    def add_method(member, namespace, result)
      return unless member.overloads.size == 1

      separator = member.kind == :instance ? '#' : '.'
      # Tapioca names the block parameters arg0, arg1...: those names mean nothing to a reader.
      signature = member.overloads.first.method_type.to_s.gsub(/(?<![\w:])::(?=[A-Z])/, '').gsub(/ arg\d+(?=[,)])/, '')
      result["#{namespace}#{separator}#{member.name}"] = signature
      result["#{namespace}##{member.name}"] ||= signature if member.kind == :singleton_instance
    end
  end
end
