# Faraday 3.0 breaking changes

> **Status: draft (2026-12-06).** A first inventory, taken from the code, `UPGRADING.md`, the `v3.0` milestone and
> the open issues. It is not complete: add a row when you find a candidate.

Statuses: `Candidate` (not decided), `In`, `Out`, `Done` (merged, and in `UPGRADING.md`).

A row moves to `In` or `Out` through a decision, see [`README.md`](README.md#decisions).

## Already announced for 3.0

`UPGRADING.md` (Faraday 2.16) tells users that these go away in 3.0. None has a runtime warning yet, see
decision R5.

| ID | Change | Source | Status |
|----|--------|--------|--------|
| B-01 | Remove `Faraday::StructCompat`: `[]`, `[]=`, `fetch` and `key?` on `RequestOptions`, `SSLOptions` and `ProxyOptions`. | `lib/faraday/struct_compat.rb` | Candidate |
| B-02 | Remove `to_h`, `empty?` and the class method `members` from the options classes and `Env`. | `lib/faraday/base_options.rb` | Candidate |
| B-03 | Remove `Faraday::Options.memoized`. | `lib/faraday/options.rb` | Candidate |

## In the `v3.0` milestone

| ID | Change | Source | Status |
|----|--------|--------|--------|
| B-04 | Different errors for open and read timeouts. | #718 | Candidate |
| B-05 | A way to get the details of a request that failed in the adapter (timeout, connection or SSL error). | #1284 | Candidate |

## Candidates from the code

| ID | Change | Source | Status |
|----|--------|--------|--------|
| B-06 | Remove the legacy `Faraday::Options` Struct, kept for third-party subclasses. | `lib/faraday/options.rb` | Candidate |
| B-07 | Remove the `in_parallel` path for parallel managers without `execute`. Depends on decision H5. | `lib/faraday/connection.rb` (`TODO`) | Candidate |
| B-08 | Remove the `UnprocessableEntityError` alias of `UnprocessableContentError`. | `lib/faraday/error.rb` | Candidate |
| B-09 | `TimeoutError` inherits from `ServerError`, although no server answered. Goes with B-04. | `lib/faraday/error.rb` | Candidate |
| B-10 | `NestedParamsEncoder` decodes Hashes with numeric keys into Arrays, unlike `Rack::Utils.parse_nested_query`. | `lib/faraday/encoders/nested_params_encoder.rb` (`FIXME`) | Candidate |
| B-11 | The JSON request middleware does not encode a `nil` body as `null`. | `lib/faraday/request/json.rb` | Candidate |

## Candidates from open issues

| ID | Change | Source | Status |
|----|--------|--------|--------|
| B-12 | A request path that starts with a scheme must not change the host of the request. | #1684 | Candidate |
| B-13 | Remove `Faraday::Utils.default_uri_parser`. | #1487 | Candidate |
| B-14 | `Faraday::Response.new` loses the body when `status` comes after `body`. | #1498 | Candidate |
| B-15 | Parameters with a `nil` value: encode the key only (today), or leave them out. | #1640 | Candidate |
| B-16 | Repeated response headers are joined with a comma. Right for most headers ([RFC 9110 §5.3](https://www.rfc-editor.org/rfc/rfc9110#section-5.3)), but not for `Set-Cookie`, which can't be split again because `Expires` dates contain commas. Keep each `Set-Cookie` value separate, with an accessor such as `get_all`. Adapters must pass repeated values separately: `faraday-net_http` reads them already joined (`each_header`). Goes with decision H7. | #1120, #1818 (closed PR #1819) | Candidate |
| B-17 | `middleware_mutex` has a race. | #1065, parked #1074 and #1075 | Candidate |
| B-18 | Connection pooling needs the settings of the HTTP connection (timeouts, proxy, bind) in `ConnectionOptions`, not only in `RequestOptions`. Goes with decision H6. | #1024 | Candidate |
| B-19 | The instrumentation middleware cannot time requests that run in parallel. Goes with decision H5. | #1381 | Candidate |
| B-20 | `Request` and `Response` cannot be converted to JSON. | #535 | Candidate |
| B-21 | Adapters cannot return extra information, such as timings. | #527 | Candidate |

## Decided elsewhere

These are breaking changes too, but their decision is in [`decisions.md`](decisions.md): the supported Ruby
versions (R2), the default adapter (H1), the streaming API (H3, H4), `in_parallel` (H5) and the header names (H7).
