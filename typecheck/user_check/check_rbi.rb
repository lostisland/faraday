# frozen_string_literal: true

# Run by `run` inside the new app (`bundle exec ruby check_rbi.rb <path to the RBI of Faraday>`):
# fails unless Tapioca exported signatures for Faraday. Without them `srb tc` would pass on
# the valid samples whatever they do, because every call would be untyped.
#
# Add a line to SIGNATURES when you add a kind of signature that the export could lose (a class
# method, an attribute, a block, an overload, a constructor of `instance`...). The patterns match
# the `sig { ... }` Tapioca writes, in the RBI notation.

require 'rbi'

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
  '::Faraday::Utils::ParamsHash#to_query' => ['returns(::String)']
}.freeze

# The floor of how many methods have a `sig` in the RBI, so that a total loss of the export
# fails even if SIGNATURES is out of date. Raise it when signatures are added.
MIN_SIGNATURES = 500

index = RBI::Index.index(RBI::Parser.parse_file(ARGV.fetch(0)))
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
problems << "Only #{count} methods have a signature, expected #{MIN_SIGNATURES} or more" if count < MIN_SIGNATURES

abort("The RBI of Faraday lost signatures:\n  #{problems.join("\n  ")}") unless problems.empty?

puts "RBI: #{count} methods with a signature, #{SIGNATURES.size} expected signatures found"
