# typed: true

# Faraday::Request::Instrumentation defaults to ActiveSupport::Notifications
# when it is loaded. ActiveSupport is not a dependency of Faraday.
module ActiveSupport
  module Notifications; end
end
