# typed: strict
# frozen_string_literal: true

module Faraday
  # What every element of the middleware stack is: an object that takes the
  # {Env} of a request and returns its {Response}. {Middleware} and {Adapter}
  # include it. A class that does not inherit from one of them can include it
  # to tell type checkers that its instances can be used in a stack.
  #
  # Faraday never checks for it: a stack still accepts any object that
  # responds to +call+. Only the signatures name it, and only as the type of
  # what a method returns ({Middleware#app}, {RackBuilder#app}), never of what
  # a method accepts.
  #
  # +call+ only forwards to +super+, so it never takes the place of an
  # implementation: one in the including class comes first, one in a
  # superclass is reached through +super+.
  module App
    # @param env [Faraday::Env]
    # @return [Faraday::Response]
    #: (Env env) -> Response
    def call(env) = super
  end
end

# App is a plain module on purpose, not an +@interface+ with an +@abstract+ method. Implementing
# an abstract method needs +override+, and then every subclass of Middleware that has its own
# signature on +call+ would need +override+ too (Sorbet error 5051).
