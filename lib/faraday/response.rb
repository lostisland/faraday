# typed: strict
# frozen_string_literal: true

require 'forwardable'

module Faraday
  # Response represents an HTTP response from making an HTTP request.
  class Response
    # Not used by Faraday any more: kept for code that reopens this class and calls +def_delegator+.
    extend Forwardable
    extend MiddlewareRegistry

    #: (?(Env | Hash[String | Symbol, untyped])? env) -> void
    def initialize(env = nil)
      @env = Env.from(env) if env
      @on_complete_callbacks = [] #: Array[Proc]
    end

    #: Env
    attr_reader :env

    #: -> Integer?
    def status
      finished? ? env.status : nil
    end

    #: -> String?
    def reason_phrase
      finished? ? env.reason_phrase : nil
    end

    # The keys are Strings. {Utils::Headers} also finds a header by Symbol or
    # in another case (+headers[:content_type]+).
    #
    # @return [Utils::Headers] the response headers, empty until the response
    #   is finished (+nil+ only on a finished Response whose Env was built by
    #   hand, as the adapters always set them; such an Env can also hold a
    #   plain Hash)
    #: -> Utils::Headers
    def headers # steep:ignore MethodBodyTypeMismatch
      if finished?
        # nil only on an Env built by hand, which no adapter does.
        env.response_headers #: as !nil
      else
        Utils::Headers.new
      end
    end

    # @param key [String, Symbol] the name of a header, in any case
    # @return [String, nil] the value of the header
    #: (Object key) -> untyped
    def [](key)
      headers[key]
    end

    # Statusless middleware may write response bodies through `Env#body`; keep
    # that representation working while preferring an explicit response body.
    #: -> untyped
    def body
      return unless finished?
      return env.response_body unless env.response_body.nil?

      env.body
    end

    #: -> URI::Generic?
    def url
      finished? ? env.url : nil
    end

    #: -> bool
    def finished?
      !!env
    end

    #: { (Env) -> void } -> self
    def on_complete(&block)
      if finished?
        yield(env)
      else
        @on_complete_callbacks << block
      end
      self
    end

    #: ((Env | Hash[String | Symbol, untyped]) env) -> self
    def finish(env)
      raise 'response already finished' if finished?

      # This is where @env is declared. #initialize only sets it when an env is
      # given, and a bare Response must keep no @env. It is untyped because the
      # reader is typed as set, like the readers of Request.
      @env = env.is_a?(Env) ? env : Env.from(env) #: untyped
      callbacks = @on_complete_callbacks
      @on_complete_callbacks = []
      callbacks.each { |callback| callback.call(@env) }
      self
    end

    #: -> bool
    def success?
      finished? && env.success?
    end

    #: -> Hash[Symbol, untyped]
    def to_hash
      {
        status: status, body: body,
        response_headers: headers,
        url: url
      }
    end

    # because @on_complete_callbacks cannot be marshalled
    #: -> Hash[Symbol, untyped]?
    def marshal_dump
      finished? ? to_hash : nil
    end

    #: (Hash[Symbol, untyped]? env) -> void
    def marshal_load(env)
      @env = Env.from(env) if env
      @on_complete_callbacks = []
    end

    # Expand the env with more properties, without overriding existing ones.
    # Useful for applying request params after restoring a marshalled Response.
    #: ((Env | Hash[String | Symbol, untyped]) request_env) -> self
    def apply_request(request_env)
      raise "response didn't finish yet" unless finished?

      @env = Env.from(request_env).update(@env)
      self
    end
  end
end

require 'faraday/response/json'
require 'faraday/response/logger'
require 'faraday/response/raise_error'
