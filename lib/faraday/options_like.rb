# typed: strict
# frozen_string_literal: true

module Faraday
  # Marker module for Options-like objects.
  #
  # It is included by the legacy {Options} (a Struct) and by {BaseOptions}, so
  # code can treat both uniformly, e.g. {Utils.deep_merge!} and {Utils.deep_dup}
  # recurse into any OptionsLike value.
  #
  # Including classes must implement +to_hash+ and +deep_dup+. The module
  # declares both as abstract, so that type checkers know that every
  # OptionsLike has them. Each one only forwards to +super+, so it never takes
  # the place of an implementation. One in the including class comes first in
  # the method resolution order. One in a superclass comes after the module
  # (+[child, OptionsLike, parent]+), and the module reaches it with +super+. A
  # class that includes the module and implements neither gets a
  # +NoMethodError+ when it calls them (and +respond_to?+ answers true, as for
  # any module method).
  #
  # Utils deep merges objects that include this module with +[]+, +[]=+ and +dup+
  # (like {Options}), or that inherit from {BaseOptions}.
  #
  # @see BaseOptions
  # @see Options
  # @abstract
  module OptionsLike
    # The values of the options as a Hash.
    #
    # @abstract
    # @return [Hash{Symbol => Object}] the values, with nested options
    #   converted to hashes
    #: -> Hash[Symbol, untyped]
    def to_hash = super

    # A copy of the options that shares no nested object with the original.
    #
    # @abstract
    # @return [OptionsLike] the copy
    #: -> self
    def deep_dup = super
  end
end
