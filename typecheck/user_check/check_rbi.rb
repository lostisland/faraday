# frozen_string_literal: true

# Run by `run` inside the new app (`bundle exec ruby check_rbi.rb <RBI of Faraday> <unpacked gem>`):
# fails unless Tapioca exported signatures for Faraday. Without them `srb tc` would pass on
# the valid samples whatever they do, because every call would be untyped.
#
# It also fails when the RBI has something that must not be in it: a note about the `typed:` sigil
# of a file. Tapioca copies the comments before a class as its documentation, even after a blank
# line. The note on why a file is not `# typed: strict` goes at the end of the file, where nothing
# is attached to it.
#
# Add a line to SIGNATURES when you add a kind of signature that the export could lose (a class
# method, an attribute, a block, an overload, a constructor of `instance`...). The patterns match
# the `sig { ... }` Tapioca writes, in the RBI notation. Fixed type members go in TYPE_MEMBERS.

require 'rbi'

rbi_path = ARGV.fetch(0)
gem_source = ARGV.fetch(1)

SIGIL_COMMENT = /\A\s*#.*typed: (true|strict)/

# The blocks of comment lines of a file that document nothing: a blank line or the end of the file follows.
def loose_comments(lines)
  blocks = (lines + ['']).slice_when { |before, after| before.start_with?('#') != after.start_with?('#') }
  blocks.each_cons(2).select { |block, after| block.first.start_with?('#') && after.first.strip.empty? }.map(&:first)
end

# method (as the RBI index names it) => parts that its `sig` must contain
SIGNATURES = {
  '::Faraday::<self>#new' => ['url: T.nilable(T.any(::Faraday::ConnectionOptions, ::String, ::URI::Generic,',
                              'block: T.nilable(T.proc.params(arg0: ::Faraday::Connection).void)',
                              'returns(::Faraday::Connection)'],
  '::Faraday::<self>#get' => ['returns(::Faraday::Response)'],
  '::Faraday::Connection#get' => ['url: T.nilable(T.any(::String, ::URI::Generic))',
                                  'block: T.nilable(T.proc.params(arg0: ::Faraday::Request).void)',
                                  'returns(::Faraday::Response)'],
  '::Faraday::Connection#post' => ['body: T.untyped', 'returns(::Faraday::Response)'],
  '::Faraday::Response#status' => ['returns(T.nilable(::Integer))'],
  '::Faraday::Response#headers' => ['returns(Faraday::Utils::Headers)'],
  '::Faraday::Response#success?' => ['returns(T::Boolean)'],
  '::Faraday::Request#options' => ['returns(::Faraday::RequestOptions)'],
  '::Faraday::Middleware#call' => ['params(env: ::Faraday::Env)', 'returns(::Faraday::Response)'],
  '::Faraday::Env#status' => ['returns(T.nilable(::Integer))'],
  '::Faraday::Env#url' => ['returns(::URI::Generic)'],
  '::Faraday::Error#response_status' => ['returns(T.nilable(::Integer))'],
  '::Faraday::RequestOptions#timeout=' => ['params(timeout: T.nilable(::Numeric))'],
  '::Faraday::SSLOptions#verify' => ['returns(T.nilable(T::Boolean))'],
  '::Faraday::Adapter::Test::Stubs#get' => ['path: T.any(::Regexp, ::String, ::URI::Generic)',
                                            'env: ::Faraday::Env, meta: T::Hash[::Symbol, T.untyped]'],
  '::Faraday::Utils::Headers#[]=' => ['params('],
  '::Faraday::Utils::Headers#key?' => ['params(key: ::Object)', 'returns(T::Boolean)'],
  '::Faraday::Utils#escape' => ['params(str: ::Object)', 'returns(::String)'],
  '::Faraday::Connection#use' => ['klass: T.any(::Symbol, T::Module[T.untyped])'],
  '::Faraday::Connection#app' => ['returns(T.all(::Faraday::App, ::Object))'],
  '::Faraday::Middleware#app' => ['returns(T.all(::Faraday::App, ::Object))'],
  '::Faraday::App#call' => ['params(env: ::Faraday::Env)', 'returns(::Faraday::Response)'],
  '::Faraday::ParamsEncoder#decode' => ['returns(T.nilable(T::Hash[::String, T.untyped]))'],
  '::Faraday::RequestOptions#params_encoder' => ['returns(T.nilable(T.all(::Faraday::ParamsEncoder, ::Object)))'],
  '::Faraday::RequestOptions#params_encoder=' => ['params(value: T.untyped)'],
  '::Faraday::MiddlewareRegistry#registered_middleware' => ['T::Module[T.untyped]'],
  '::Faraday::Connection#host' => ['returns(T.nilable(::String))'],
  '::Faraday::Response#[]' => ['params(key: ::Object)'],
  '::Faraday::Utils::ParamsHash#to_query' => ['returns(::String)'],
  # From rbi/faraday.rbi, see check_fallback_rbi.rb
  '::Faraday::RackBuilder#use' => ['klass: T.any(T::Module[T.untyped], ::Symbol)'],
  '::Faraday::Utils::Headers#select!' => ['returns(T.nilable(T.self_type))']
}.freeze

# type member (as the RBI index names it) => what the RBI must say about it. A class that fixes the
# type members of its generic parent (`#: [K = String, V = untyped]`) is not generic for users.
TYPE_MEMBERS = {
  '::Faraday::Utils::Headers::K' => 'type_member { { fixed: String } }',
  '::Faraday::Utils::Headers::V' => 'type_member { { fixed: T.untyped } }',
  '::Faraday::Utils::ParamsHash::K' => 'type_member { { fixed: String } }',
  '::Faraday::Utils::ParamsHash::V' => 'type_member { { fixed: T.untyped } }'
}.freeze

# The floor of how many methods have a `sig` in the RBI, so that a total loss of the export
# fails even if SIGNATURES is out of date. Raise it when signatures are added.
MIN_SIGNATURES = 600

index = RBI::Index.index(RBI::Parser.parse_file(rbi_path))
methods = index.keys.flat_map { |name| index[name] }.grep(RBI::Method)
count = methods.count { |method| method.sigs.any? }

problems = SIGNATURES.filter_map do |name, parts|
  sigs = index[name].grep(RBI::Method).flat_map(&:sigs).map { |sig| sig.string.gsub(/\s+/, ' ').strip }
  if sigs.empty?
    "#{name} has no signature in the RBI"
  elsif sigs.none? { |sig| parts.all? { |part| sig.include?(part) } }
    "#{name} should have a signature with #{parts.map { |part| "`#{part}`" }.join(', ')}, it has #{sigs.join(' and ')}"
  end
end
problems += TYPE_MEMBERS.filter_map do |name, value|
  found = index[name].grep(RBI::TypeMember).map(&:value)
  next if found == [value]

  "#{name} should be `#{value}` in the RBI, it is #{found.empty? ? 'missing' : found.join(' and ')}"
end
rbi_lines = File.readlines(rbi_path, chomp: true, encoding: 'UTF-8')

# Tapioca itself drops the comment lines that have a sigil, so this only fails if a version stops doing so.
# (The first line of the RBI is its own sigil.)
rbi_lines.each_with_index.drop(1).each do |line, number|
  next unless line.match?(SIGIL_COMMENT)

  problems << "The RBI has a comment about a sigil on line #{number + 1}: #{line.strip}"
end

# What does get through is the other lines of such a note, so look for them. A note is a comment
# about a sigil that is not the documentation of the code under it (a blank line or the end of the
# file follows it), and none of its lines may be a comment in the RBI.
rbi_comments = rbi_lines.drop(1).map(&:strip).grep(/\A#/).to_h { |line| [line.sub(/\A#\s?/, ''), true] }
Dir[File.join(gem_source, 'lib', '**', '*.rb')].each do |file|
  notes = loose_comments(File.readlines(file, chomp: true, encoding: 'UTF-8'))
  notes = notes.select { |block| block.grep(SIGIL_COMMENT).any? }
  leaked = notes.flatten.map { |line| line.sub(/\A#\s?/, '') }.select { |line| rbi_comments.key?(line) }
  leaked.reject! { |line| line.empty? || line.match?(/\A\w+:/) } # the sigil lines themselves, and blank lines
  next if leaked.empty?

  name = file.delete_prefix("#{gem_source}/")
  problems << "A note on a `typed:` sigil in #{name} is in the RBI as documentation: #{leaked.first}"
end

problems << "Only #{count} methods have a signature, expected #{MIN_SIGNATURES} or more" if count < MIN_SIGNATURES

abort("The RBI of Faraday is not as expected:\n  #{problems.join("\n  ")}") unless problems.empty?

puts "RBI: #{count} methods with a signature, #{SIGNATURES.size} expected signatures found"
