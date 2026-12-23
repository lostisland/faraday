# middleware Specification

## Purpose
The middleware stack: how users add request and response middleware, how middleware is written and registered, and the request, response and env objects that flow through it.

<!-- covers: Faraday::Middleware Faraday::MiddlewareRegistry Faraday::RackBuilder::* Faraday::App Faraday::Request::* Faraday::Response Faraday::Response::Json Faraday::Response::Logger Faraday::Env Faraday::Logging::* -->

## Requirements

### Requirement: Stack configuration
A connection's builder SHALL accept `request`, `response`, `use` and `adapter` calls, and SHALL run request middleware in the order added and response processing in reverse order.

#### Scenario: Ordering
- **WHEN** a user adds middleware A then B with `use`
- **THEN** A sees the request before B, and B sees the completed response before A

### Requirement: Registered middleware by symbol
Middleware SHALL be addressable by a registered symbol, and Faraday SHALL ship `:json`, `:url_encoded`, `:authorization` and `:instrumentation` request middleware and `:json`, `:logger` and `:raise_error` response middleware.

#### Scenario: Built-in symbol
- **WHEN** a user calls `f.response :json`
- **THEN** response bodies with a JSON content type are parsed into Ruby objects

#### Scenario: Unknown symbol
- **WHEN** a user calls `f.request :does_not_exist`
- **THEN** a `Faraday::Error` naming the unknown key is raised

### Requirement: Writing middleware
A subclass of `Faraday::Middleware` SHALL be able to implement `on_request(env)` and `on_complete(env)` without calling the next app itself, and SHALL receive its options as `options`.

#### Scenario: Hooks only
- **WHEN** a middleware defines only `on_request` and `on_complete`
- **THEN** both hooks run once per request and the request still reaches the adapter

### Requirement: Locked stack
The middleware stack SHALL become immutable after the first request, and changing it afterwards SHALL raise `Faraday::RackBuilder::StackLocked`.

#### Scenario: Modify after request
- **WHEN** a user calls `conn.builder.use` after `conn.get` has run
- **THEN** `Faraday::RackBuilder::StackLocked` is raised
