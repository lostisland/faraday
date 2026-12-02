# typed: strict
# frozen_string_literal: true

# Faraday namespace.
module Faraday
  # Faraday error base class.
  class Error < StandardError
    # The response the error was built with, if any: the Hash that +RaiseError+ builds (with the
    # keys +:status+, +:headers+, +:body+ and +:request+), or the {Faraday::Response} or
    # {Faraday::Env} that a middleware passed in. It is +nil+ for an error without a response,
    # such as a connection error. It is untyped, because documented code reads it as a Hash
    # (+e.response[:status]+), which a union with +Response+ and +Env+ would reject.
    #
    # @return [Hash, Faraday::Response, Faraday::Env, nil]
    #: untyped
    attr_reader :response

    # The exception this error wraps, if it was built from one.
    #: Exception?
    attr_reader :wrapped_exception

    # @param exc [Exception, Hash, Faraday::Env, #to_s, nil] the exception to wrap, a response, or a message
    # @param response [Hash, Faraday::Response, Faraday::Env, nil] the response, if +exc+ is not one
    #: (?Object? exc, ?(Hash[Symbol, untyped] | Response | Env)? response) -> void
    def initialize(exc = nil, response = nil)
      @wrapped_exception = nil unless defined?(@wrapped_exception)
      @response = nil unless defined?(@response)
      super(exc_msg_and_response!(exc, response))
    end

    #: -> Array[String]?
    def backtrace
      if @wrapped_exception
        @wrapped_exception.backtrace
      else
        super
      end
    end

    #: -> String
    def inspect
      inner = +''
      inner << " wrapped=#{@wrapped_exception.inspect}" if @wrapped_exception
      inner << " response=#{@response.inspect}" if @response
      inner << " #{super}" if inner.empty?
      %(#<#{self.class}#{inner}>)
    end

    # @return [Integer, nil] the HTTP status of the response, if there is one
    #: -> Integer?
    def response_status
      return unless @response

      @response.is_a?(Faraday::Response) ? @response.status : @response[:status]
    end

    # @return [Hash, nil] the HTTP headers of the response, if there is one. The keys are
    #   usually Strings, but the Hash of a response can have any.
    #: -> Hash[untyped, untyped]?
    def response_headers
      return unless @response

      @response.is_a?(Faraday::Response) ? @response.headers : @response[:headers]
    end

    # @return [Object, nil] the body of the response, if there is one. It is whatever the response
    #   middleware made of it (a String, a parsed Hash or Array, ...), so it is untyped.
    #: -> untyped
    def response_body
      return unless @response

      @response.is_a?(Faraday::Response) ? @response.body : @response[:body]
    end

    protected

    # Pulls out potential parent exception and response hash, storing them in
    # instance variables.
    # exc      - Either an Exception, a string message, or a response hash.
    # response - Hash
    #              :status  - Optional integer HTTP response status
    #              :headers - String key/value hash of HTTP response header
    #                         values.
    #              :body    - Optional string HTTP response body.
    #              :request - Hash
    #                           :method   - Symbol with the request HTTP method.
    #                           :url      - URI object with the url requested.
    #                           :url_path - String with the url path requested.
    #                           :params   - String key/value hash of query params
    #                                     present in the request.
    #                           :headers  - String key/value hash of HTTP request
    #                                     header values.
    #                           :body     - String HTTP request body.
    #
    # If a subclass has to call this, then it should pass a string message
    # to `super`. See NilStatusError.
    #: (Object? exc, ?(Hash[Symbol, untyped] | Response | Env)? response) -> String
    def exc_msg_and_response!(exc, response = nil)
      if @response.nil? && @wrapped_exception.nil?
        # Split in three, because Sorbet takes the declaration of a variable from a single assignment.
        wrapped_exception, msg, wrapped_response = exc_msg_and_response(exc, omit_request_data(response))
        @wrapped_exception = wrapped_exception #: Exception?
        @response = wrapped_response #: untyped
        return msg
      end

      exc.to_s
    end

    # Pulls out potential parent exception and response hash.
    #: (Object? exc, ?(Hash[Symbol, untyped] | Response | Env)? response) -> [Exception?, String, (Hash[Symbol, untyped] | Response | Env)?]
    def exc_msg_and_response(exc, response = nil)
      case exc
      when Exception
        [exc, exc.message, response]
      when Hash
        [nil, build_error_message_from_hash(exc), exc]
      when Faraday::Env
        sanitized = omit_request_data(exc)
        message =
          if sanitized.equal?(exc)
            build_error_message_from_env(exc)
          else
            fallback_error_message(exc.status)
          end
        [nil, message, sanitized]
      else
        [nil, exc.to_s, response]
      end
    end

    private

    # When the RaiseError middleware opted this request out of request data
    # (`include_request: false`), it marks the Env. Build a fresh Response from
    # response fields alone to preserve APIs such as `on_complete` without
    # retaining request fields or custom members from the original Env.
    # The body reads the explicit `response_body` member because `Env#body`
    # aliases to the request body while the status is nil.
    #: ((Hash[Symbol, untyped] | Response | Env)? response) -> (Hash[Symbol, untyped] | Response | Env)?
    def omit_request_data(response)
      env =
        case response
        when Faraday::Response
          response.env if response.finished?
        when Faraday::Env
          response
        end
      return response unless env.is_a?(Faraday::Env) && env[:include_request] == false

      Faraday::Response.new(
        status: env.status,
        response_headers: env.response_headers,
        response_body: env.response_body
      )
    end

    #: (Hash[Symbol, untyped] hash) -> String
    def build_error_message_from_hash(hash)
      # Be defensive with external Hash objects - they might be missing keys
      status = hash.fetch(:status, nil)
      request = hash.fetch(:request, nil)

      return fallback_error_message(status) if request.nil?

      method = request.fetch(:method, nil)
      url = request.fetch(:url, nil)
      build_status_error_message(status, method, url)
    end

    #: (Env env) -> String
    def build_error_message_from_env(env)
      # Faraday::Env is internal - we can make reasonable assumptions about its structure
      build_status_error_message(env.status, env.method, env.url)
    end

    #: (untyped status, untyped method, untyped url) -> String
    def build_status_error_message(status, method, url)
      method_str = method ? method.to_s.upcase : ''
      url_str = url ? url.to_s : ''
      "the server responded with status #{status} for #{method_str} #{url_str}"
    end

    #: (untyped status) -> String
    def fallback_error_message(status)
      "the server responded with status #{status} - method and url are not available " \
        'due to include_request: false on Faraday::Response::RaiseError middleware'
    end
  end

  # Faraday client error class. Represents 4xx status responses.
  class ClientError < Error
  end

  # Raised by Faraday::Response::RaiseError in case of a 400 response.
  class BadRequestError < ClientError
  end

  # Raised by Faraday::Response::RaiseError in case of a 401 response.
  class UnauthorizedError < ClientError
  end

  # Raised by Faraday::Response::RaiseError in case of a 403 response.
  class ForbiddenError < ClientError
  end

  # Raised by Faraday::Response::RaiseError in case of a 404 response.
  class ResourceNotFound < ClientError
  end

  # Raised by Faraday::Response::RaiseError in case of a 407 response.
  class ProxyAuthError < ClientError
  end

  # Raised by Faraday::Response::RaiseError in case of a 408 response.
  class RequestTimeoutError < ClientError
  end

  # Raised by Faraday::Response::RaiseError in case of a 409 response.
  class ConflictError < ClientError
  end

  # Raised by Faraday::Response::RaiseError in case of a 422 response.
  class UnprocessableContentError < ClientError
  end

  # Used to provide compatibility with legacy error name.
  UnprocessableEntityError = UnprocessableContentError

  # Raised by Faraday::Response::RaiseError in case of a 429 response.
  class TooManyRequestsError < ClientError
  end

  # Faraday server error class. Represents 5xx status responses.
  class ServerError < Error
  end

  # A unified client error for timeouts.
  class TimeoutError < ServerError
    #: (?Object? exc, ?(Hash[Symbol, untyped] | Response | Env)? response) -> void
    def initialize(exc = 'timeout', response = nil)
      super
    end
  end

  # Raised by Faraday::Response::RaiseError in case of a nil status in response.
  class NilStatusError < ServerError
    #: (Object? exc, ?(Hash[Symbol, untyped] | Response | Env)? response) -> void
    def initialize(exc, response = nil)
      exc_msg_and_response!(exc, response)
      super('http status could not be derived from the server response')
    end
  end

  # A unified error for failed connections.
  class ConnectionFailed < Error
  end

  # A unified client error for SSL errors.
  class SSLError < Error
  end

  # Raised by middlewares that parse the response, like the JSON response middleware.
  class ParsingError < Error
  end

  # Raised by Faraday::Middleware and subclasses when invalid default_options are used
  class InitializationError < Error
  end
end
