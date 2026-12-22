# frozen_string_literal: true

# Removes from the doc comments of lib/ the tag types that repeat the type signature, the ones
# that yard/check.rb reports: `@param url [String, nil] The base URL.` becomes
# `@param url The base URL.`. A tag left with no description and no continuation line is removed
# (except `@yieldparam`, which names a block parameter): the docs get it back from the signature.
# It then checks that the docs of every object are the same as before (a type list that only
# repeated +untyped+, such as `[Object, nil]`, counts as the same as the signature's `Object`).
#
#   bundle exec ruby yard/remove_repeated_types.rb [--dry-run]
require 'yard'

# Reads lib/ with the options of .yardopts.
# @return [Hash{String => Array}] the description and the tags of each object, by path
def snapshot
  YARD::Registry.clear
  YardRbsComments::TypeTags.duplicates.clear if defined?(YardRbsComments)
  YARD::CLI::Yardoc.run('--no-output', '--no-save', '--no-stats', '--quiet')
  YARD::Registry.all.to_h do |object|
    tags = object.tags.reject { |tag| tag.tag_name == 'rbs_signature' }
                 .map { |tag| [tag.tag_name, tag.name.to_s, YardRbsComments::YardTypes.normalize(tag.types), tag.text.to_s] }
                 .sort_by(&:inspect)
    [object.path, [object.docstring.to_s, tags]]
  end
end

# @return [Regexp] the tag, with its type list in group 1 and the name in group 2 or 3
def tag_pattern(tag, name)
  return /(#\s*#{Regexp.escape(tag)})\s+\[[^\]]*\]/ unless name

  name = Regexp.escape(name)
  /(#\s*#{Regexp.escape(tag)}\s+)(?:\[[^\]]*\]\s+(#{name})\b|(#{name})\s+\[[^\]]*\])/
end

# Removes the type of one tag in the comment at range (1-based line numbers).
# @return [Integer, nil] the index of the line, if nothing else is left on it
def remove_type(lines, range, tag, name)
  pattern = tag_pattern(tag, name)
  index = ((range.first - 1)..(range.last - 1)).find { |i| lines[i]&.match?(pattern) }
  abort "#{tag} #{name} not found in lines #{range}" unless index

  lines[index] = lines[index].sub(pattern) { name ? "#{Regexp.last_match(1)}#{name}" : Regexp.last_match(1) }
  rest = lines[index].sub(/\A\s*#\s*@\w+(\s+#{Regexp.escape(name.to_s)})?/, '').strip
  index if rest.empty? && tag != '@yieldparam' && !continued?(lines, index)
end

# @return [Boolean] whether the next line continues the description of the tag on this line
def continued?(lines, index)
  following = lines[index + 1]
  return false if following.nil? || following.match?(/\A\s*#[:|]/) || !following.match?(/\A\s*#\s*\S/)

  following[/\A\s*#(\s*)/, 1].size > lines[index][/\A\s*#(\s*)@/, 1].size
end

BLANK = /\A\s*#\s*\n\z/

# Deletes the lines, and a blank comment line that was next to one of them, unless it still
# separates two parts of the comment.
# @return [Integer] the number of blank lines deleted
def delete_lines(lines, indexes)
  blanks = 0
  indexes.sort.reverse_each do |index|
    lines.delete_at(index)
    while index.positive? && lines[index - 1].match?(BLANK) &&
          (lines[index].match?(BLANK) || !lines[index].match?(/\A\s*#(?![:|])/))
      lines.delete_at(index - 1)
      index -= 1
      blanks += 1
    end
  end
  blanks
end

dry_run = ARGV.include?('--dry-run')
before = snapshot
edits = Hash.new { |hash, file| hash[file] = [] }
YardRbsComments::TypeTags.duplicates.uniq.each do |entry|
  path, tag, name = entry.split
  object = YARD::Registry.at(path)
  # An alias has a copy of the comment of its method, which is edited instead.
  edits[object.file] << [object.docstring.line_range, tag, name] if object.docstring.line_range
end

# Every file is edited in memory first, so that a tag the script cannot find leaves lib/ untouched.
counts = Hash.new(0)
contents = edits.to_h do |file, list|
  lines = File.readlines(file)
  empty = list.uniq.filter_map { |range, tag, name| remove_type(lines, range, tag, name) }
  counts[:types] += list.uniq.size
  counts[:tags] += empty.size
  counts[:blanks] += delete_lines(lines, empty)
  [file, lines.join]
end
contents.each { |file, content| File.write(file, content) } unless dry_run

puts "#{counts[:types]} repeated types in #{edits.size} files: #{counts[:tags]} tags were left without " \
     "a description and are removed, with #{counts[:blanks]} blank comment lines"
exit if dry_run || edits.empty?

after = snapshot
changed = (before.keys | after.keys).reject { |path| before[path] == after[path] }
left = YardRbsComments::TypeTags.duplicates.uniq.select { |entry| YARD::Registry.at(entry.split.first).docstring.line_range }
abort "The docs of these objects changed:\n#{changed.join("\n")}" unless changed.empty?
abort "Still repeated:\n#{left.join("\n")}" unless left.empty?
puts 'The docs are the same as before.'
