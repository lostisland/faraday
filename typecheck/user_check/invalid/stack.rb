# typed: true
# frozen_string_literal: true

require 'faraday'

class StackMiddleware < Faraday::Middleware; end

# The signatures of the RackBuilder methods that pass their arguments on come from rbi/faraday.rbi
builder = Faraday::RackBuilder.new
builder.use 'StackMiddleware' # error: 7002 Expected `T.any(T::Module[T.untyped], Symbol)` but found `String(
builder.use # error: 7004 Not enough arguments provided for method `Faraday::RackBuilder#use`
builder.request 'json' # error: 7002 Expected `Symbol` but found `String("json")`
builder.insert nil, StackMiddleware # error: 7002 but found `NilClass` for argument `index`
builder.insert_before 1.5, StackMiddleware # error: 7002 but found `Float(1.500000)` for argument `index`
builder.swap # error: 7004 Not enough arguments provided for method `Faraday::RackBuilder#swap`

# A connection takes the same as its stack
Faraday.new.use 'StackMiddleware' # error: 7002 but found `String("StackMiddleware")` for argument `klass`

# So do those of Headers and ParamsHash: the keys are Strings
headers = Faraday::Utils::Headers.new
puts headers.fetch # error: 7004 Not enough arguments provided for method `Faraday::Utils::Headers#fetch`
puts headers.fetch('Accept') { |key| key.nope + 1 } # error: 7003 Method `nope` does not exist on `String`
headers.delete_if { |key, _value| key.nope } # error: 7003 Method `nope` does not exist on `String`
puts headers.select! { |_key, value| value }.keys # error: 7003 Method `keys` does not exist on `NilClass`
puts headers.keep_if.nope # error: 7003 Method `nope` does not exist on `T::Enumerator[[String, T.untyped]]`
params = Faraday::Utils::ParamsHash.new
puts params.fetch # error: 7004 Not enough arguments provided for method `Faraday::Utils::ParamsHash#fetch`
puts params.keys.first&.nope # error: 7003 Method `nope` does not exist on `String`
params.each_key { |key| puts key.nope } # error: 7003 Method `nope` does not exist on `String`
