# frozen_string_literal: true

# Checks that each type signature of lib/ shows up in the "Signature" section of its method in
# the API docs (an `@rbs_signature` tag, see yard/rbs_comments.rb), and never in a description,
# and that no YARD tag repeats a type of the signature (see YardRbsComments::TypeTags).
# CI runs it in the "linting" job, after `yard doc --fail-on-warning`.
#
#   bundle exec ruby yard/check.rb
require 'yard'

# Parses the files listed in .yardopts, with its options (including `--load yard/rbs_comments.rb`).
YARD::CLI::Yardoc.run('--no-output', '--no-save', '--no-stats', '--quiet')

unless defined?(YardRbsComments)
  abort 'yard/check.rb: .yardopts does not load yard/rbs_comments.rb (`--load yard/rbs_comments.rb`)'
end
abort 'yard/check.rb: the rbs gem is missing, so the tags of the docs get no types' unless defined?(RBS::Parser)

sources = Hash.new { |cache, file| cache[file] = File.readlines(file) }
problems = []
signatures = 0

YARD::Registry.all.each do |object|
  next unless object.file && object.line

  # The signature is the comment right above the definition: `#:` lines and their `#|` lines.
  source = sources[object.file]
  index = object.line - 2
  signature = []
  while index >= 0 && source[index].match?(/\A\s*#[:|]/)
    signature.unshift(source[index].strip.delete_prefix('#').strip)
    index -= 1
  end

  docs = [object.docstring, *object.tags.map(&:text)].compact.flat_map(&:lines).map(&:strip)
  stray = docs.find do |line|
    signature.include?(line) || line.match?(YardRbsComments::SIGNATURE) || line.match?(YardRbsComments::SORBET_ONLY)
  end
  problems << "#{object.file}:#{object.line}: #{object.path} shows `#{stray}` in its docs" if stray
  next if signature.empty?

  if object.has_tag?(:rbs_signature)
    signatures += 1
  else
    problems << "#{object.file}:#{object.line}: #{object.path} has a type signature, but no Signature section"
  end
end

abort 'yard/check.rb: no type signature in the docs. Is yard/rbs_comments.rb broken?' if signatures.zero?
abort(problems.join("\n")) unless problems.empty?

# A tag that repeats a type of the signature, by the place of its comment: the reader and the
# writer of an attr_accessor share one. An alias has a copy of the comment, without a place.
repeated = YardRbsComments::TypeTags.duplicates.uniq.filter_map do |entry|
  path, tag, name = entry.split
  object = YARD::Registry.at(path)
  line = object.docstring.line_range&.first
  ["#{object.file}:#{line}", tag, name].compact.join(' ') if line
end.uniq
unless repeated.empty?
  abort "These tags repeat a type of their signature, write it in the signature only:\n#{repeated.join("\n")}\n" \
        'Remove them with `bundle exec ruby yard/remove_repeated_types.rb`.'
end

puts "yard/check.rb: #{signatures} documented objects show their type signature"
