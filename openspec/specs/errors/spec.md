# errors Specification

## Purpose
The error classes Faraday raises and how the `:raise_error` middleware maps HTTP statuses to them.

<!-- covers: Faraday::Error Faraday::ClientError Faraday::ServerError Faraday::BadRequestError Faraday::UnauthorizedError Faraday::ForbiddenError Faraday::ResourceNotFound Faraday::ProxyAuthError Faraday::RequestTimeoutError Faraday::ConflictError Faraday::UnprocessableContentError Faraday::TooManyRequestsError Faraday::NilStatusError Faraday::ConnectionFailed Faraday::TimeoutError Faraday::SSLError Faraday::ParsingError Faraday::Response::RaiseError -->

## Requirements

### Requirement: Error hierarchy
Every error Faraday raises for a failed request SHALL be a subclass of `Faraday::Error`, and SHALL expose the response (status, headers, body) when one was received.

#### Scenario: Rescue everything
- **WHEN** a request fails for any network or HTTP-status reason
- **THEN** `rescue Faraday::Error` catches it

### Requirement: Status mapping
With `:raise_error` enabled, a 4xx response SHALL raise `Faraday::ClientError` or its status-specific subclass (400, 401, 403, 404, 407, 408, 409, 422, 429), a 5xx response SHALL raise `Faraday::ServerError`, and a missing status SHALL raise `Faraday::NilStatusError`.

#### Scenario: Not found
- **WHEN** the server responds 404
- **THEN** `Faraday::ResourceNotFound` is raised

#### Scenario: Allowed status
- **WHEN** the middleware is configured with `allowed_statuses: [404]` and the server responds 404
- **THEN** no error is raised

### Requirement: Request data in errors
Errors raised by `:raise_error` SHALL include the request data unless the middleware is configured with `include_request: false`.

#### Scenario: Opt out
- **WHEN** the middleware is configured with `include_request: false`
- **THEN** the raised error's response hash has no `:request` key
