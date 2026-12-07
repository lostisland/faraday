# typed: strict
# frozen_string_literal: true

module Faraday
  # An object that turns the parameters of a request into a query string and
  # back. {NestedParamsEncoder} and {FlatParamsEncoder} extend it. Another
  # encoder can extend it (a module) or include it (a class with instances) to
  # tell type checkers what it is.
  #
  # Faraday never checks for it: any object with +encode+ and +decode+ can be
  # a params encoder. Only the signatures name it, and only as the type of
  # what a method returns ({RequestOptions#params_encoder},
  # {Utils.default_params_encoder}), never of what a method accepts.
  #
  # Both methods only forward to +super+, so they never take the place of an
  # implementation.
  module ParamsEncoder
    # @param params [Hash, Array, nil] the parameters
    # @return [String, nil] the query string
    #: (untyped params) -> String?
    def encode(params) = super

    # @param query [String, nil] the query string
    # @return [Hash{String => Object}, nil] the parameters
    #: (String? query) -> Hash[String, untyped]?
    def decode(query) = super
  end
end
