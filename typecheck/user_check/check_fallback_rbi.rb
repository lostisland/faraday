# frozen_string_literal: true

# Run by `run` inside the new app (`bundle exec ruby check_fallback_rbi.rb <RBI of Faraday> <unpacked gem>`):
# checks rbi/faraday.rbi, the hand-written signatures of the methods that cannot have a comment
# signature in lib/ (they forward their arguments with `...`, call `super` in a way Sorbet cannot
# follow, or are made by `alias` or `def_delegators`).
#
# Tapioca merges that file into the RBI it generates for the gem, and on any disagreement it
# keeps the generated side without a word. So nothing tells us when a hand-written signature
# stops reaching users. This script fails when a method of rbi/faraday.rbi
#   1. is not defined by the gem any more (Tapioca would export it all the same);
#   2. has a comment signature in lib/ (that one wins, the hand-written one is dead);
#   3. does not have its hand-written signatures in the merged RBI (they are dropped when the
#      parameter list differs from the one Tapioca generates: same count, same kinds).
# It also fails when
#   4. rbi/faraday.rbi has a comment (Tapioca would copy it to users as documentation) or a
#      constant that does not start with `::` (Tapioca flattens the nesting);
#   5. a public method of the merged RBI has no signature at all: give it a comment signature in
#      lib/, or one in rbi/faraday.rbi if it cannot have a comment signature.

require 'rbi'
require 'faraday'

rbi_path = ARGV.fetch(0)
gem_source = ARGV.fetch(1)
fallback_path = File.join(gem_source, 'rbi', 'faraday.rbi')

# Every method and attribute of an RBI tree, with the name of its class or module and its
# visibility. The parser leaves a bare `private` as a node of its own, before the methods it covers.
def each_method(tree, scope = nil, &block)
  visibility = :public
  tree.nodes.each do |node|
    case node
    when RBI::Visibility then visibility = node.visibility
    when RBI::SingletonClass then each_method(node, "#{scope}.singleton_class", &block)
    when RBI::Scope then each_method(node, node.fully_qualified_name, &block)
    when RBI::Method, RBI::Attr
      owner = node.is_a?(RBI::Method) && node.is_singleton ? "#{scope}.singleton_class" : scope
      yield node, owner, node.visibility.public? ? visibility : node.visibility.visibility
    end
  end
end

def sigs_of(node)
  node.sigs.map { |sig| sig.string.gsub(/\s+/, ' ').strip }
end

# Whether the lines of comment right above a definition have a comment signature (`#:`).
def comment_signature?(file, line)
  lines = File.readlines(file, chomp: true, encoding: 'UTF-8')
  above = lines[0, line - 1].reverse.take_while { |text| text.strip.start_with?('#') }
  above.any? { |text| text.strip.start_with?('#:') }
end

def owner_of(scope)
  names = scope.delete_suffix('.singleton_class').split('::').reject(&:empty?)
  mod = names.inject(Object) { |parent, name| parent.const_get(name, false) }
  scope.end_with?('.singleton_class') ? mod.singleton_class : mod
end

merged = Hash.new { |hash, key| hash[key] = [] }
unsigned = []
each_method(RBI::Parser.parse_file(rbi_path)) do |node, scope, visibility|
  names = node.is_a?(RBI::Attr) ? node.names.map(&:to_s) : [node.name]
  names.each { |name| merged[[scope, name]] << node }
  unsigned.concat(names.map { |name| "#{scope}##{name}" }) if visibility == :public && node.sigs.empty?
end

problems = []
fallback_lines = File.readlines(fallback_path, chomp: true, encoding: 'UTF-8')
fallback_lines.each_with_index do |line, index|
  next unless line.strip.start_with?('#')

  problems << "rbi/faraday.rbi:#{index + 1}: no comments in this file, Tapioca copies them to users"
end
fallback_lines.grep_v(/\A(class|module) /).join("\n").scan(/(?<![\w:])[A-Z]\w*(?:::[A-Z]\w*)*/).uniq.each do |constant|
  next if constant == 'T' || constant.start_with?('T::')

  problems << "rbi/faraday.rbi: write `::#{constant}`, Tapioca flattens the nesting"
end

count = 0
each_method(RBI::Parser.parse_file(fallback_path)) do |node, scope, _visibility|
  count += 1
  name = "#{scope}##{node.name}"
  begin
    method = owner_of(scope).instance_method(node.name.to_sym)
  rescue NameError
    problems << "#{name} is in rbi/faraday.rbi, but the gem does not define it"
    next
  end

  file, line = method.source_location
  if file && comment_signature?(file, line)
    problems << "#{name} has a comment signature in lib/: remove it from rbi/faraday.rbi"
  elsif merged[[scope, node.name]].none? { |other| sigs_of(other) == sigs_of(node) }
    found = merged[[scope, node.name]].flat_map { |other| sigs_of(other) }
    problems << "#{name}: the signature of rbi/faraday.rbi is not in the RBI of Tapioca " \
                "(does the parameter list match the code?), which has #{found.empty? ? 'none' : found.join(' and ')}"
  end
end

unless unsigned.empty?
  problems << "Public methods without a signature in the RBI: #{unsigned.join(', ')}. Add a comment " \
              'signature in lib/, or a signature in rbi/faraday.rbi if the method cannot have one'
end

abort("rbi/faraday.rbi does not reach users as written:\n  #{problems.join("\n  ")}") unless problems.empty?

puts "rbi/faraday.rbi: #{count} methods, all merged; no public method without a signature"
