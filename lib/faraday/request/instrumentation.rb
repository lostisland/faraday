# typed: strict
# frozen_string_literal: true

module Faraday
  class Request
    # Middleware for instrumenting Requests.
    class Instrumentation < Faraday::Middleware
      # Options class used in Request::Instrumentation class.
      #
      # The readers return the defaults when a value is not set (or is +nil+
      # or +false+). The default instrumenter is looked up only when it is
      # read, because ActiveSupport is not a dependency of Faraday.
      class Options < Faraday::BaseOptions
        MEMBERS = %i[name instrumenter].freeze

        #: String?
        attr_writer :name

        #: untyped
        attr_writer :instrumenter

        # @return [String] the name of the instrumentation, +request.faraday+ by default
        #: () -> String
        def name
          @name || 'request.faraday'
        end

        # @return [#instrument] the instrumenter, +ActiveSupport::Notifications+ by default
        #: () -> untyped
        def instrumenter
          @instrumenter || ActiveSupport::Notifications # steep:ignore UnknownConstant
        end
      end

      # Instruments requests using Active Support.
      #
      # Measures time spent only for synchronous requests.
      #
      # @example Using ActiveSupport::Notifications to measure time spent
      #   for Faraday requests.
      #   ActiveSupport::Notifications
      #     .subscribe('request.faraday') do |name, starts, ends, _, env|
      #     url = env[:url]
      #     http_method = env[:method].to_s.upcase
      #     duration = ends - starts
      #     $stderr.puts '[%s] %s %s (%.3f s)' %
      #       [url.host, http_method, url.request_uri, duration]
      #   end
      # @param app [#call]
      # @param options [nil, Hash, Options] Options hash
      # @option options [String] :name ('request.faraday')
      #   Name of the instrumenter
      # @option options [#instrument] :instrumenter (ActiveSupport::Notifications)
      #   Active Support instrumenter class, or any object that implements
      #   `instrument(name, payload) { ... }`.
      #: (untyped app, ?(Hash[untyped, untyped] | Faraday::Request::Instrumentation::Options)? options) -> void
      def initialize(app, options = nil)
        super(app)
        options = Options.from(options)
        @name = options.name #: String
        @instrumenter = options.instrumenter #: untyped
      end

      # @param env [Faraday::Env]
      #: (Faraday::Env env) -> Faraday::Response
      def call(env)
        @instrumenter.instrument(@name, env) do
          @app.call(env)
        end
      end
    end
  end
end

Faraday::Request.register_middleware(instrumentation: Faraday::Request::Instrumentation)
