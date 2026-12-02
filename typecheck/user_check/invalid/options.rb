# typed: true
# frozen_string_literal: true

require 'faraday'

# A timeout is a number
request_options = Faraday::RequestOptions.new
request_options.timeout = 'ten' # error: 7002 Assigning a value to `timeout`

# Unset options are nil, so they cannot be used as a number
puts request_options.timeout + 1 # error: 7003 Method `+` does not exist on `NilClass`

# An option that does not exist
request_options.timout = 5 # error: 7003 Setter method `timout=` does not exist

# `verify` is a boolean
Faraday::SSLOptions.new.verify = 'peer' # error: 7002 Assigning a value to `verify`
