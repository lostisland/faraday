# connection Specification

## Purpose
How users create a connection and make HTTP requests with it: `Faraday.new`, the module-level helpers, the per-verb request methods and the connection, request, SSL and proxy options.

<!-- covers: Faraday Faraday::Connection Faraday::ConnectionOptions Faraday::RequestOptions Faraday::SSLOptions Faraday::ProxyOptions Faraday::Options Faraday::BaseOptions Faraday::OptionsLike Faraday::InitializationError -->

## Requirements

### Requirement: Build a connection
`Faraday.new` SHALL return a `Faraday::Connection` configured from an optional base URL, an options hash and an optional block that receives the connection to configure its middleware stack.

#### Scenario: Base URL and block
- **WHEN** a user calls `Faraday.new(url: "https://example.com") { |f| f.request :json }`
- **THEN** the connection's `url_prefix` is `https://example.com/` and its stack includes the JSON request middleware

### Requirement: Per-verb request methods
A connection SHALL expose `get`, `head`, `delete` and `trace` taking `(url, params, headers)`, and `post`, `put` and `patch` taking `(url, body, headers)`; each SHALL accept a block that receives the request before it runs and SHALL return a `Faraday::Response`.

#### Scenario: GET with params
- **WHEN** a user calls `conn.get("/items", { page: 2 })`
- **THEN** a GET request is sent to `/items?page=2` relative to the base URL and a `Faraday::Response` is returned

#### Scenario: Unknown verb
- **WHEN** `run_request` is called with a method that is not a supported HTTP verb
- **THEN** an `ArgumentError` is raised

### Requirement: Default adapter
A connection built without an explicit adapter SHALL use `Faraday.default_adapter`, which defaults to `:net_http` and MAY be changed globally by the user.

#### Scenario: Global default
- **WHEN** a user sets `Faraday.default_adapter = :test` and builds a connection without an adapter
- **THEN** requests on that connection go through the `:test` adapter
