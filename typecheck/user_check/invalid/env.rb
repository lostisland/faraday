# typed: true
# frozen_string_literal: true

require 'faraday'

env = Faraday::Env.new
puts env.status >= 400 # error: 7003 Method `>=` does not exist on `NilClass`
Faraday::Utils.basic_header_from(:user) # error: 7004 Not enough arguments
