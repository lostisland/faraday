# frozen_string_literal: true

# Loaded by typecheck/rbs/runtime_check (through RUBYOPT) before the specs. It installs RBS::Test
# (rbs/test/setup, configured by the RBS_TEST_* variables that the script sets) and makes it record
# each type error instead of raising it, so that the specs run as usual. At exit it writes the
# errors to the JSON file named by FARADAY_RBS_TEST_REPORT, for the script to compare.

require 'json'
require 'rbs/test/setup'

# Collects the type errors of RBS::Test.
module FaradayRbsTest
  ERRORS = Hash.new { |hash, key| hash[key] = { 'count' => 0, 'example' => nil, 'location' => nil } }
  SPEC_FRAME = %r{/spec/(?!support/)}

  # The value's class, or `nil` for a `nil` value and for errors that have no value.
  def self.value_class(error)
    return unless error.respond_to?(:value)
    return 'nil' if error.value.nil?

    RBS::Test::Errors.class_name(RBS::Test::CLASS.bind_call(error.value)).then do |name|
      name.start_with?('#<') ? 'anonymous' : name
    end
  end

  def self.record(errors, locations)
    errors.each do |error|
      tag = RBS::Test::Errors.method_tag(error).delete_prefix('[').delete_suffix(']')
      kind = error.class.name.split('::').last
      entry = ERRORS[[tag, kind, value_class(error)].join("\t")]
      entry['count'] += 1
      next if entry['example']

      entry['example'] = RBS::Test::Errors.to_string(error)
      frame = locations.find { |location| SPEC_FRAME.match?(location.path.to_s) }
      entry['location'] = frame && "#{frame.path.to_s.sub(%r{\A.*/spec/}, 'spec/')}:#{frame.lineno}"
    end
  end

  # Records the errors of a call instead of raising them.
  module Recording
    def call(receiver, trace)
      super
    rescue RBS::Test::Tester::TypeError => e
      FaradayRbsTest.record(e.errors, caller_locations)
      nil
    end
  end
end

RBS::Test::Tester::MethodCallTester.prepend(FaradayRbsTest::Recording)

at_exit do
  report = FaradayRbsTest::ERRORS.map do |key, entry|
    method, error, value = key.split("\t", -1)
    { 'method' => method, 'error' => error, 'value' => (value unless value.empty?) }.merge(entry)
  end
  File.write(ENV.fetch('FARADAY_RBS_TEST_REPORT'), JSON.pretty_generate(report))
end
