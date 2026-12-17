# frozen_string_literal: true

# Prints the RBI that Tapioca makes for Faraday as RBS, for sig/faraday.rbs. typecheck/rbs/generate
# runs it in the bundle of its temporary app, which has the `rbi` gem (a dependency of Tapioca):
#
#   ruby rbi_to_rbs.rb faraday@x.y.z.rbi faraday.rbs
#
# The `rbi` gem prints RBS with `RBI::RBSPrinter`, but up to rbi 0.5.0 some of its output is not
# valid RBS (Shopify/rbi#689). The rewrites below make up for it, and can go once a release of
# `rbi` does it right:
#
# - `class << self` becomes `def self.` methods (RBS has no singleton class blocks);
# - `protected` methods become public (RBS has `public` and `private` only);
# - a generic class with no type arguments (`Hash`, `Set`...) or fewer than RBS wants
#   (`T::Enumerator[Elem]`) gets `untyped` ones, and `Class[...]`/`Module[...]` become
#   `Class`/`Module` (they take no arguments in RBS);
# - the type members of a class that fixes them (`Utils::Headers`) become the arguments of its
#   superclass, and every use of them in the class is replaced by the fixed type;
# - a block parameter without a signature is optional, like every Ruby block;
# - `requires_ancestor` becomes the self type of the module (`module M : Ancestor`).
#
# It also leaves out what is noise in RBS: Tapioca's `pkg:gem/...` location comments, and the
# `extend T::Generic` of the classes with type members. And it writes an untyped block as
# `(*untyped, **untyped) -> untyped` instead of `(?) -> untyped`, which RBS < 3.5 cannot parse.

require 'rbi'
require 'stringio'

# Rewrites an RBI tree and prints it as RBS.
class RbiToRbs
  # Generic classes of the core and the stdlib, with the number of their type parameters in RBS.
  GENERICS = {
    'Array' => 1, 'Enumerable' => 1, 'Enumerator' => 2, 'Enumerator::Lazy' => 2, 'Hash' => 2, 'Range' => 1,
    'Set' => 1, 'Struct' => 1
  }.freeze

  HEADER = <<~RBS
    # Generated from the RBS comments in lib/ and from rbi/faraday.rbi: do not edit.
    # Run `ruby typecheck/rbs/generate` to update it, see "Type Checking" in .github/CONTRIBUTING.md.
  RBS

  def initialize(source)
    @tree = RBI::Parser.parse_string(source)
  end

  def rbs
    @tree.comments.clear
    drop_locations(@tree)
    apply_visibility(@tree)
    flatten_singleton_classes(@tree)
    rewrite(@tree, {})
    out = StringIO.new
    Printer.new(out: out, max_line_length: 120).visit(@tree)
    # The printer also puts three spaces after the colon of a signature on several lines.
    rbs = out.string.gsub('(?) -> untyped', '(*untyped, **untyped) -> untyped').gsub(/: {2,}\(\n/, ": (\n")
    "#{HEADER}\n#{rbs}"
  end

  private

  # `# pkg:gem/faraday#lib/faraday.rb:92` comments, and the blank comment line above them: their
  # line numbers would make every change to lib/ a change to sig/faraday.rbs.
  def drop_locations(node)
    if node.is_a?(RBI::NodeWithComments)
      comments = node.comments
      index = comments.index { |comment| comment.text.start_with?('pkg:gem/') }
      comments.slice!((index.positive? && comments[index - 1].text.strip.empty? ? index - 1 : index)..index) if index
    end
    node.nodes.each { |child| drop_locations(child) } if node.is_a?(RBI::Tree)
  end

  # Tapioca writes `private` and `protected` lines, which apply to the definitions below them,
  # inside the scope only. Each method and attribute gets its own visibility instead, so that
  # moving the methods out of `class << self` keeps it. Protected ones become public.
  def apply_visibility(tree)
    visibility = RBI::Public.new
    tree.nodes.dup.each do |node|
      case node
      when RBI::Visibility
        visibility = node.protected? ? RBI::Public.new : node
        node.detach
      when RBI::Method, RBI::Attr then node.visibility = visibility
      when RBI::Tree then apply_visibility(node)
      end
    end
  end

  def flatten_singleton_classes(tree)
    tree.nodes.dup.each do |node|
      next unless node.is_a?(RBI::Tree)
      next flatten_singleton_classes(node) unless node.is_a?(RBI::SingletonClass)

      node.nodes.each do |child|
        raise "Unexpected #{child.class} in `class << self` of #{tree}" unless child.is_a?(RBI::Method)

        child.is_singleton = true
        child.parent_tree = tree
      end
      tree.nodes[tree.nodes.index(node), 1] = node.nodes
    end
  end

  def rewrite(tree, fixed)
    if tree.is_a?(RBI::Class)
      fixed = fixed.merge(fix_type_members(tree))
      generic_superclass(tree)
    end
    tree = self_types(tree) || tree if tree.is_a?(RBI::Module)
    tree.nodes.dup.each do |node|
      case node
      when RBI::Tree then rewrite(node, fixed)
      when RBI::Method, RBI::Attr then rewrite_member(node, fixed)
      when RBI::Const then rewrite_const(node, fixed)
      end
    end
  end

  # `K = type_member { { fixed: String } }` in `class Headers < ::Hash`.
  def fix_type_members(klass)
    members = klass.nodes.grep(RBI::TypeMember)
    return {} if members.empty?

    fixed = members.to_h do |member|
      type = member.value[/fixed: (.+?) \} \}\z/, 1] or raise "Type member without a fixed type: #{member}"
      [member.name, RBI::Type.parse_string(type)]
    end
    members.each(&:detach)
    superclass = klass.superclass_name or raise "#{klass.name} fixes type members but has no superclass"
    klass.nodes.grep(RBI::Extend).select { |node| node.names == ['T::Generic'] }.each(&:detach)
    params = fixed.values.map(&:rbs_string).join(', ')
    klass.superclass_name = "#{superclass}[#{params}]"
    fixed
  end

  # `requires_ancestor { Faraday::BaseOptions }` (from `# @requires_ancestor:`) is the self type of
  # the module in RBS: `module StructCompat : ::Faraday::BaseOptions`. The printer only writes it as
  # a comment, so the module is replaced by a copy whose name carries it. Returns the copy.
  def self_types(mod)
    ancestors = mod.nodes.grep(RBI::RequiresAncestor)
    return if ancestors.empty?

    ancestors.each(&:detach)
    names = ancestors.map { |node| "::#{node.name.delete_prefix('::')}" }.join(', ')
    copy = RBI::Module.new("#{mod.name} : #{names}", comments: mod.comments)
    mod.nodes.dup.each { |node| copy << node }
    mod.replace(copy)
    copy
  end

  # `class Options < ::Struct` (Sorbet does not ask for the type members there).
  def generic_superclass(klass)
    arity = GENERICS[klass.superclass_name.to_s.delete_prefix('::')]
    klass.superclass_name = "#{klass.superclass_name}[#{Array.new(arity, 'untyped').join(', ')}]" if arity
  end

  def rewrite_member(node, fixed)
    node.sigs.each do |sig|
      add_no_block(node, sig)
      sig.params.map! { |param| RBI::SigParam.new(param.name, convert(param.type, fixed), comments: param.comments) }
      sig.return_type = convert(sig.return_type, fixed)
    end
  end

  # An overload of rbi/faraday.rbi without the block (`Headers#delete_if` returns an Enumerator)
  # has a parameter less than the method. `NilClass` is how the printer leaves a block out.
  def add_no_block(method, sig)
    block = method.params.last
    return unless block.is_a?(RBI::BlockParam) && sig.params.size == method.params.size - 1

    sig.params << RBI::SigParam.new(block.name, 'NilClass')
  end

  # Tapioca writes a constant as `X = T.let(T.unsafe(nil), Set)`.
  def rewrite_const(node, fixed)
    type = node.value[/\AT\.let\(T\.unsafe\(nil\), (.+)\)\z/, 1]
    return unless type

    value = "T.let(T.unsafe(nil), #{type_string(convert(type, fixed))})"
    node.replace(RBI::Const.new(node.name, value, comments: node.comments))
  end

  def convert(type, fixed)
    type = RBI::Type.parse_string(type) if type.is_a?(String)
    TypeRewriter.new(fixed).visit(type)
  end

  # A type, as the RBI parser reads it back.
  def type_string(type)
    type.to_rbi
  end

  # Returns a new type with the rewrites of the file header applied.
  class TypeRewriter
    def initialize(fixed)
      @fixed = fixed
    end

    def visit(type)
      case type
      when RBI::Type::Simple then simple(type)
      when RBI::Type::Generic then generic(type)
      when RBI::Type::Nilable then RBI::Type::Nilable.new(visit(type.type))
      when RBI::Type::Any then RBI::Type::Any.new(type.types.map { |t| visit(t) })
      when RBI::Type::All then RBI::Type::All.new(type.types.map { |t| visit(t) })
      when RBI::Type::Tuple then RBI::Type::Tuple.new(type.types.map { |t| visit(t) })
      when RBI::Type::Shape then RBI::Type::Shape.new(type.types.transform_values { |t| visit(t) })
      when RBI::Type::Proc then proc_type(type)
      else class_or_module(type)
      end
    end

    private

    def simple(type)
      name = type.name.delete_prefix('::')
      return @fixed.fetch(name) if @fixed.key?(name)

      arity = GENERICS[name.delete_prefix('T::')]
      return type unless arity

      RBI::Type::Generic.new(type.name, *Array.new(arity) { RBI::Type.untyped })
    end

    # Sorbet's `T::Enumerator[Elem]` has one type parameter, RBS's `Enumerator` has two (and a
    # default for the second only from RBS 3.10).
    def generic(type)
      params = type.params.map { |t| visit(t) }
      arity = GENERICS.fetch(type.name.delete_prefix('::').delete_prefix('T::'), params.size)
      params.fill(RBI::Type.untyped, params.size...arity)
      RBI::Type::Generic.new(type.name, *params)
    end

    def class_or_module(type)
      case type
      when RBI::Type::Class then RBI::Type::Simple.new('::Class')
      when RBI::Type::Module then RBI::Type::Simple.new('::Module')
      else type
      end
    end

    def proc_type(type)
      copy = RBI::Type::Proc.new
      copy.params(**type.proc_params.transform_values { |t| visit(t) })
      copy.returns(visit(type.proc_returns))
      bind = type.proc_bind
      copy.bind(visit(bind)) if bind
      copy
    end
  end

  # `RBI::RBSPrinter` with Ruby's optional blocks for methods without a signature.
  class Printer < RBI::RBSPrinter
    def visit_block_param(_node)
      print('?{ (*untyped, **untyped) -> untyped } ')
    end
  end
end

if $PROGRAM_NAME == __FILE__
  input, output = ARGV
  abort 'Usage: ruby rbi_to_rbs.rb INPUT.rbi OUTPUT.rbs' unless input && output

  File.write(output, RbiToRbs.new(File.read(input)).rbs)
end
