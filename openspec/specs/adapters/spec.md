# adapters Specification

## Purpose
The adapter contract that lets Faraday run over different HTTP libraries, the adapter registry, parallel requests and the built-in test adapter.

<!-- covers: Faraday::Adapter::* Faraday::AdapterRegistry -->

## Requirements

### Requirement: Adapter contract
An adapter SHALL be a subclass of `Faraday::Adapter` that performs the request described by the env, saves the response with `save_response`, and maps library-specific failures to `Faraday::ConnectionFailed`, `Faraday::TimeoutError` or `Faraday::SSLError`.

#### Scenario: Timeout mapping
- **WHEN** the underlying HTTP library times out
- **THEN** the adapter raises `Faraday::TimeoutError`

### Requirement: Test adapter
Faraday SHALL ship a `:test` adapter whose stubs match requests by verb, path, and optionally headers and body, and SHALL raise `Faraday::Adapter::Test::Stubs::NotFound` for an unmatched request.

#### Scenario: Unmatched request
- **WHEN** a request is made that no stub matches
- **THEN** `Faraday::Adapter::Test::Stubs::NotFound` is raised

### Requirement: Parallel requests
`Connection#in_parallel` SHALL run the requests made in its block through the adapter's parallel manager when the adapter supports parallelism, and SHALL warn and run them sequentially when it does not.

#### Scenario: Unsupported adapter
- **WHEN** `in_parallel` is used with an adapter without parallel support
- **THEN** a warning is printed and each request runs in turn
