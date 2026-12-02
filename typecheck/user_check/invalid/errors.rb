# typed: true
# frozen_string_literal: true

require 'faraday'

begin
  raise Faraday::ConnectionFailed, 'refused'
rescue Faraday::Error => e
  # The status is nil for an error without a response
  puts e.response_status + 1 # error: 7003 Method `+` does not exist on `NilClass`
  puts e.wrapped_exception.message # error: 7003 Method `message` does not exist on `NilClass`
  puts e.status # error: 7003 Method `status` does not exist on `Faraday::Error`
end
