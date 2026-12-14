# params-encoding Specification

## Purpose
How query parameters and URL-encoded bodies are encoded and decoded, and the header and params helpers users interact with.

<!-- covers: Faraday::ParamsEncoder Faraday::NestedParamsEncoder Faraday::FlatParamsEncoder Faraday::EncodeMethods Faraday::DecodeMethods Faraday::Utils::* -->

## Requirements

### Requirement: Default encoder
Query parameters SHALL be encoded with `Faraday::NestedParamsEncoder` by default, and a user MAY select `Faraday::FlatParamsEncoder` or any object responding to `encode` and `decode` through the request options.

#### Scenario: Nested hash
- **WHEN** a user sends `{ a: { b: 1 } }` as params with the default encoder
- **THEN** the query string is `a%5Bb%5D=1`

#### Scenario: Flat arrays
- **WHEN** the flat encoder is selected and params are `{ a: [1, 2] }`
- **THEN** the query string is `a=1&a=2`

### Requirement: Case-insensitive headers
Request and response headers SHALL be stored in `Faraday::Utils::Headers`, which looks up keys case-insensitively.

#### Scenario: Lookup
- **WHEN** a response has a `Content-Type` header
- **THEN** `response.headers["content-type"]` returns its value
