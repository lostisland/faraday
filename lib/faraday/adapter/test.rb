# typed: strict
# frozen_string_literal: true

require 'json'
require 'timeout'

module Faraday
  class Adapter
    # @example
    #   test = Faraday::Connection.new do
    #     use Faraday::Adapter::Test do |stub|
    #       # Define matcher to match the request
    #       stub.get '/resource.json' do
    #         # return static content
    #         [200, {'Content-Type' => 'application/json'}, 'hi world']
    #       end
    #
    #       # response with content generated based on request
    #       stub.get '/showget' do |env|
    #         [200, {'Content-Type' => 'text/plain'}, env[:method].to_s]
    #       end
    #
    #       # A regular expression can be used as matching filter
    #       stub.get /\A\/items\/(\d+)\z/ do |env, meta|
    #         # in case regular expression is used, an instance of MatchData
    #         # can be received
    #         [200,
    #          {'Content-Type' => 'text/plain'},
    #          "showing item: #{meta[:match_data][1]}"
    #         ]
    #       end
    #
    #      # Test the request body is the same as the stubbed body
    #      stub.post('/bar', 'name=YK&word=call') { [200, {}, ''] }
    #
    #      # You can pass a proc as a stubbed body and check the request body in your way.
    #      # In this case, the proc should return true or false.
    #      stub.post('/foo', ->(request_body) do
    #        JSON.parse(request_body).slice('name') == { 'name' => 'YK' } }) { [200, {}, '']
    #      end
    #
    #       # You can set strict_mode to exactly match the stubbed requests.
    #       stub.strict_mode = true
    #     end
    #   end
    #
    #   resp = test.get '/resource.json'
    #   resp.body # => 'hi world'
    #
    #   resp = test.get '/showget'
    #   resp.body # => 'get'
    #
    #   resp = test.get '/items/1'
    #   resp.body # => 'showing item: 1'
    #
    #   resp = test.get '/items/2'
    #   resp.body # => 'showing item: 2'
    #
    #   resp = test.post '/bar', 'name=YK&word=call'
    #   resp.status # => 200
    #
    #   resp = test.post '/foo', JSON.dump(name: 'YK', created_at: Time.now)
    #   resp.status # => 200
    class Test < Faraday::Adapter
      #: Faraday::Adapter::Test::Stubs
      attr_accessor :stubs

      # A stack of Stubs
      class Stubs
        class NotFound < StandardError
        end

        # @param strict_mode [Boolean]
        # @yield [stubs] to define the stubs
        # @yieldparam stubs [Stubs]
        #: (?strict_mode: bool) ?{ (Faraday::Adapter::Test::Stubs stubs) -> void } -> void
        def initialize(strict_mode: false, &block)
          # { get: [Stub, Stub] }
          @stack = {} #: Hash[Symbol, Array[Faraday::Adapter::Test::Stub]]
          @consumed = {} #: Hash[Symbol, Array[Faraday::Adapter::Test::Stub]]
          @strict_mode = strict_mode
          @stubs_mutex = Monitor.new #: Monitor
          yield(self) if block_given?
        end

        # @return [Boolean] true if no stub is defined
        #: () -> bool
        def empty?
          @stack.empty?
        end

        # Finds the stub that matches the request, and the stub is consumed.
        #
        # @param env [Faraday::Env]
        # @return [Array(Stub, Hash), false, nil] the stub and the metadata for its block
        #   (+:match_data+ with a Regexp path), or +false+ or +nil+ if no stub matches
        #: (Faraday::Env env) -> ([Faraday::Adapter::Test::Stub, Hash[Symbol, untyped]] | FalseClass)?
        def match(env)
          request_method = env[:method]
          return false unless @stack.key?(request_method)

          # The key was just checked: Sorbet does not know that +Hash#[]+ finds it.
          stack = @stack[request_method] #: as !nil
          consumed = (@consumed[request_method] ||= [])

          @stubs_mutex.synchronize do
            stub_and_meta = matches?(stack, env)
            if stub_and_meta
              stub, meta = stub_and_meta
              removed = stack.delete(stub)
              consumed << removed unless removed.nil?
              return stub, meta
            end
          end
          matches?(consumed, env)
        end

        #: (
        #|   String | Regexp | URI::Generic path,
        #|   ?Hash[untyped, untyped]? headers
        #| ) {
        #|   (Faraday::Env env, Hash[Symbol, untyped] meta) -> Array[untyped]
        #| } -> void
        def get(path, headers = {}, &block)
          new_stub(:get, path, headers, &block)
        end

        #: (
        #|   String | Regexp | URI::Generic path,
        #|   ?Hash[untyped, untyped]? headers
        #| ) {
        #|   (Faraday::Env env, Hash[Symbol, untyped] meta) -> Array[untyped]
        #| } -> void
        def head(path, headers = {}, &block)
          new_stub(:head, path, headers, &block)
        end

        #: (
        #|   String | Regexp | URI::Generic path,
        #|   ?untyped body,
        #|   ?Hash[untyped, untyped]? headers
        #| ) {
        #|   (Faraday::Env env, Hash[Symbol, untyped] meta) -> Array[untyped]
        #| } -> void
        def post(path, body = nil, headers = {}, &block)
          new_stub(:post, path, headers, body, &block)
        end

        #: (
        #|   String | Regexp | URI::Generic path,
        #|   ?untyped body,
        #|   ?Hash[untyped, untyped]? headers
        #| ) {
        #|   (Faraday::Env env, Hash[Symbol, untyped] meta) -> Array[untyped]
        #| } -> void
        def put(path, body = nil, headers = {}, &block)
          new_stub(:put, path, headers, body, &block)
        end

        #: (
        #|   String | Regexp | URI::Generic path,
        #|   ?untyped body,
        #|   ?Hash[untyped, untyped]? headers
        #| ) {
        #|   (Faraday::Env env, Hash[Symbol, untyped] meta) -> Array[untyped]
        #| } -> void
        def patch(path, body = nil, headers = {}, &block)
          new_stub(:patch, path, headers, body, &block)
        end

        #: (
        #|   String | Regexp | URI::Generic path,
        #|   ?Hash[untyped, untyped]? headers
        #| ) {
        #|   (Faraday::Env env, Hash[Symbol, untyped] meta) -> Array[untyped]
        #| } -> void
        def delete(path, headers = {}, &block)
          new_stub(:delete, path, headers, &block)
        end

        #: (
        #|   String | Regexp | URI::Generic path,
        #|   ?Hash[untyped, untyped]? headers
        #| ) {
        #|   (Faraday::Env env, Hash[Symbol, untyped] meta) -> Array[untyped]
        #| } -> void
        def options(path, headers = {}, &block)
          new_stub(:options, path, headers, &block)
        end

        # Removes all stubs, including the ones that have already been consumed.
        #: () -> void
        def clear
          @stubs_mutex.synchronize do
            @stack.clear
            @consumed.clear
          end
        end

        # Raises an error if any of the stubbed calls have not been made.
        #: () -> void
        def verify_stubbed_calls
          failed_stubs = []
          @stack.each do |method, stubs|
            next if stubs.empty?

            failed_stubs.concat(
              stubs.map do |stub|
                "Expected #{method} #{stub}."
              end
            )
          end
          raise failed_stubs.join(' ') unless failed_stubs.empty?
        end

        # Set strict_mode. If the value is true, this adapter tries to find matched requests strictly,
        # which means that all of a path, parameters, and headers must be the same as an actual request.
        #: (bool value) -> void
        def strict_mode=(value)
          @strict_mode = value
          @stack.each_value do |stubs|
            stubs.each do |stub|
              stub.strict_mode = value
            end
          end
        end

        protected

        #: (
        #|   Symbol request_method,
        #|   String | Regexp | URI::Generic path,
        #|   ?Hash[untyped, untyped]? headers,
        #|   ?untyped body
        #| ) {
        #|   (Faraday::Env env, Hash[Symbol, untyped] meta) -> Array[untyped]
        #| } -> Array[Faraday::Adapter::Test::Stub]
        def new_stub(request_method, path, headers = {}, body = nil, &block)
          normalized_path, host =
            if path.is_a?(Regexp)
              path
            else
              [
                Faraday::Utils.normalize_path(path),
                Faraday::Utils.URI(path).host
              ]
            end
          path, query = normalized_path.is_a?(String) ? normalized_path.split('?') : normalized_path
          headers = Utils::Headers.new(headers)

          stub = Stub.new(host, path, query, headers, body, @strict_mode, block) # steep:ignore ArgumentTypeMismatch
          (@stack[request_method] ||= []) << stub
        end

        # @param stack [Array<Stub>]
        # @param env [Faraday::Env]
        # @return [Array(Stub, Hash), nil] the first stub that matches and its metadata
        #: (Array[Faraday::Adapter::Test::Stub] stack, Faraday::Env env) -> [Faraday::Adapter::Test::Stub, Hash[Symbol, untyped]]?
        def matches?(stack, env)
          stack.each do |stub|
            match_result, meta = stub.matches?(env)
            return stub, meta if match_result
          end
          nil
        end
      end

      # Stub request
      class Stub
        #: String?
        attr_accessor :host

        #: (String | Regexp)?
        attr_accessor :path

        #: String?
        attr_accessor :query

        #: (Faraday::Utils::Headers | Hash[untyped, untyped])?
        attr_accessor :headers

        # A String, Proc, Hash or Array to match the body of the request against.
        #
        #: untyped
        attr_accessor :body

        #: bool?
        attr_accessor :strict_mode

        #: Proc?
        attr_accessor :block

        # All arguments are optional, like the positional arguments of a Struct.
        #
        # @param host [String, nil]
        # @param path [String, Regexp, nil]
        # @param query [String, nil]
        # @param headers [Faraday::Utils::Headers, Hash, nil]
        # @param body [String, Proc, Hash, Array, nil]
        # @param strict_mode [Boolean, nil]
        # @param block [Proc, nil] the response of the stub
        #: (
        #|   ?String? host,
        #|   ?(String | Regexp)? path,
        #|   ?String? query,
        #|   ?(Faraday::Utils::Headers | Hash[untyped, untyped])? headers,
        #|   ?untyped body,
        #|   ?bool? strict_mode,
        #|   ?Proc? block
        #| ) -> void
        def initialize(host = nil, path = nil, query = nil, headers = nil, body = nil, strict_mode = nil, block = nil) # rubocop:disable Metrics/ParameterLists
          @host = host
          @path = path
          @query = query
          @headers = headers
          @body = body
          @strict_mode = strict_mode
          @block = block
        end

        # Compares every attribute. {Stubs#match} relies on it: it removes the
        # stubs that are equal to the matching one from the stack.
        #
        # @param other [Object]
        # @return [Boolean]
        #: (untyped other) -> bool
        def ==(other)
          return false unless other.instance_of?(self.class)

          attributes == other.attributes
        end

        # @param other [Object]
        # @return [Boolean]
        #: (untyped other) -> bool
        def eql?(other)
          return false unless other.instance_of?(self.class)

          attributes.eql?(other.attributes)
        end

        # @return [Integer] a hash code that matches {#eql?}
        #: () -> Integer
        def hash
          [self.class, attributes].hash
        end

        # @param env [Faraday::Env]
        # @return [Array(Boolean, Hash)] whether the request matches, and the metadata for the block
        #: (Faraday::Env env) -> [bool, Hash[Symbol, untyped]]
        def matches?(env)
          request_host = env[:url].host
          request_path = Faraday::Utils.normalize_path(env[:url].path)
          request_headers = env.request_headers
          request_body = env[:body]

          # meta is a hash used as carrier
          # that will be yielded to consumer block
          meta = {}
          [(host.nil? || host == request_host) &&
            path_match?(request_path, meta) &&
            params_match?(env) &&
            body_match?(request_body) &&
            headers_match?(request_headers), meta]
        end

        # @param request_path [String]
        # @param meta [Hash] receives the +:match_data+ of a Regexp path
        # @return [Boolean]
        #: (String request_path, Hash[Symbol, untyped] meta) -> bool
        def path_match?(request_path, meta)
          expected_path = path
          if expected_path.is_a?(Regexp)
            !!(meta[:match_data] = expected_path.match(request_path))
          else
            expected_path == request_path
          end
        end

        # @param env [Faraday::Env]
        # @return [Boolean]
        #: (Faraday::Env env) -> bool
        def params_match?(env)
          request_params = env[:params]
          # Not nil: {Test#call} sets the default encoder before it looks for a stub.
          # @type var encoder: Faraday::ParamsEncoder & Object
          encoder = env.params_encoder #: as !nil
          params = encoder.decode(query) || {}

          if strict_mode
            return Set.new(params) == Set.new(request_params)
          end

          params.keys.all? do |key|
            request_params[key] == params[key]
          end
        end

        # @param request_headers [Faraday::Utils::Headers]
        # @return [Boolean]
        #: (Faraday::Utils::Headers request_headers) -> bool
        def headers_match?(request_headers)
          # Stubs always sets the headers, and a Stub without headers fails here, as before.
          if strict_mode
            # Only Headers has +equivalent?+: a plain Hash fails here too, as before.
            # @type var strict_headers: Faraday::Utils::Headers
            strict_headers = headers #: as Faraday::Utils::Headers
            headers_with_user_agent = strict_headers.dup.tap do |hs|
              # NOTE: Set User-Agent in case it's not set when creating Stubs.
              #       Users would not want to set Faraday's User-Agent explicitly.
              hs[:user_agent] ||= Connection::USER_AGENT
            end
            return headers_with_user_agent.equivalent?(request_headers)
          end

          # @type var expected_headers: Faraday::Utils::Headers | Hash[untyped, untyped]
          expected_headers = headers #: as !nil
          expected_headers.keys.all? do |key|
            # Read again for each key, as before.
            # @type var current_headers: Faraday::Utils::Headers | Hash[untyped, untyped]
            current_headers = headers #: as !nil
            request_headers[key] == current_headers[key]
          end
        end

        # @param request_body [Object] the body the adapter received
        # @return [Boolean] true if the stub has no body, or its body matches
        #: (untyped request_body) -> bool
        def body_match?(request_body)
          return true if body.to_s.empty?

          case body
          when Proc
            body.call(request_body)
          when Hash, Array
            request_body == body || json_body_match?(request_body)
          else
            request_body == body
          end
        end

        # The JSON request middleware encodes a Hash or Array body before the
        # adapter sees it, so compare the decoded request body with the stub
        # body, which is round-tripped through JSON to turn its keys into strings.
        #
        # @param request_body [Object] the body the adapter received
        # @return [Boolean] true if request_body is JSON equal to the stub body
        #: (untyped request_body) -> bool
        def json_body_match?(request_body)
          return false unless request_body.is_a?(String)

          JSON.parse(request_body) == JSON.parse(JSON.generate(body))
        rescue JSON::ParserError
          false
        end

        #: () -> String
        def to_s
          "#{path} #{body}"
        end

        protected

        # @return [Array] the value of each attribute
        #: () -> Array[untyped]
        def attributes
          [host, path, query, headers, body, strict_mode, block]
        end
      end

      # @param app [#call]
      # @param stubs [Stubs, nil] the stubs, a new empty Stubs by default
      # @yield [stubs] to define the stubs
      # @yieldparam stubs [Stubs]
      #: (untyped app, ?Faraday::Adapter::Test::Stubs? stubs) ?{ (Faraday::Adapter::Test::Stubs stubs) -> void } -> void
      def initialize(app, stubs = nil, &block)
        super(app)
        @stubs = stubs || Stubs.new #: Faraday::Adapter::Test::Stubs
        configure(&block) if block
      end

      # @yield [stubs] to define the stubs
      # @yieldparam stubs [Stubs]
      #: () { (Faraday::Adapter::Test::Stubs stubs) -> void } -> void
      def configure(&block)
        yield(stubs)
      end

      # @param env [Faraday::Env]
      #: (Faraday::Env env) -> Faraday::Response
      def call(env)
        super

        encoder = (env.request.params_encoder ||= Faraday::Utils.default_params_encoder)
        env[:params] = encoder.decode(env[:url].query) || {}
        # @type var stub: Stub?
        stub, meta = stubs.match(env)

        unless stub
          raise Stubs::NotFound, "no stubbed request for #{env[:method]} " \
                                 "#{env[:url]} #{env[:body]} #{env[:headers]}"
        end

        # Stubs always sets the block, and a stub without a block fails here, as before.
        # @type var block_for_arity: Proc
        block_for_arity = stub.block #: as !nil
        block_arity = block_for_arity.arity
        # Untyped: Sorbet cannot splat an array whose size it does not know.
        block_args = if block_arity >= 0
                       [env, meta].take(block_arity)
                     else
                       [env, meta]
                     end #: as untyped

        timeout = request_timeout(:open, env[:request])
        timeout ||= request_timeout(:read, env[:request])

        status, headers, body =
          if timeout
            ::Timeout.timeout(timeout, Faraday::TimeoutError) do
              stub.block.call(*block_args) # steep:ignore NoMethod
            end
          else
            stub.block.call(*block_args) # steep:ignore NoMethod
          end

        # We need to explicitly pass `reason_phrase = nil` here to avoid keyword args conflicts.
        #   See https://github.com/lostisland/faraday/issues/1444
        # TODO: remove `nil` explicit reason_phrase once Ruby 3.0 becomes minimum req. version
        save_response(env, status, body, headers, nil)

        @app.call(env)
      end
    end
  end
end

Faraday::Adapter.register_middleware(test: Faraday::Adapter::Test)
