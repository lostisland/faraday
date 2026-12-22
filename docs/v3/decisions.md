# Faraday 3.0 decisions

> **Status: draft (2026-12-06).** A first list of the questions we know about. None has an issue yet.

How a decision is opened, made and recorded is in [`README.md`](README.md#decisions). ★ marks a decision that
needs every core maintainer.

When a decision is made, change its status to `Accepted`, `Rejected` or `Deferred`, and add the outcome in one
sentence with the issue number, for example: `Accepted: main becomes 3.0 (#1800)`.

## R: Release

| ID | Question | Options | Status |
|----|----------|---------|--------|
| R1 ★ | Where does the 3.0 work go? | (a) `main` becomes 3.0 and a `2.x` branch takes fixes. (b) A `v3` integration branch, like `typecheck`, and `main` stays 2.x until the first beta. | Open |
| R2 ★ | Which Ruby versions does 3.0 support? | Today it is 3.0 and later. Tapioca already needs 3.3 (#1759). Decide the minimum, and the rule for dropping a version later. | Open |
| R3 ★ | How long is 2.x supported after 3.0.0? | Security fixes only, or bug fixes too, and until when. | Open |
| R4 | Which pre-releases do we make, and what must be true for each? | For example: alpha when the specs are stable, beta when the API is frozen, release candidate when the official adapters and middleware pass. | Open |
| R5 ★ | Does every removal in 3.0 get a runtime deprecation warning in a last 2.x release first? | (a) Yes: an app that runs on that release with no warnings is ready for 3.0. (b) Only where a warning is cheap. Today the 2.16 deprecations have no warning. | Open |
| R6 | How do the `lostisland` adapters and middleware follow? | (a) One release of each that supports 2.x and 3.x. (b) A new major version of each for 3.x. | Open |
| R7 | When and where do we ask the community for input? | A pinned issue or a discussion, now or once the scope is agreed. | Open |
| R8 | Do we use a GitHub Project board, or only the milestone and the tracking issues? | — | Open |

## S: Specs

| ID | Question | Options | Status |
|----|----------|---------|--------|
| S1 ★ | Which RFCs are the source of truth, and for what? | Candidates: RFC 9110 (semantics), 9112 (HTTP/1.1), 9113 (HTTP/2), 3986 (URIs), 7578 (multipart), 8259 (JSON). Decide what a spec does where Faraday differs from the RFC on purpose. | Open |
| S2 | Where do the three specs live? | (a) All in this repository. (b) Core here, the adapter and middleware specs in their own repository, next to the templates. | Open |
| S3 | Do we first specify what 2.x does, then propose 3.0 as changes to it? | (a) Yes: every 3.0 change is a reviewed spec change. (b) No: write the 3.0 specs directly. | Open |
| S4 ★ | How does an adapter or a middleware prove that it follows its spec? | (a) Shared RSpec examples shipped with Faraday, one per requirement (see #1554). (b) The spec text only. | Open |
| S5 | Which OpenSpec version and workflow do we use, and does CI validate the specs? | — | Open |
| S6 | Are the specs published on the documentation website? | — | Open |

## H: HTTP/2 and streaming

| ID | Question | Options | Status |
|----|----------|---------|--------|
| H1 ★ | Which adapter gives HTTP/2, and what is the default adapter? | `faraday-net_http` is the default and Net::HTTP has no HTTP/2. (a) Keep it as the default. (b) Change the default to an adapter with HTTP/2. (c) No default adapter. | Open |
| H2 | How does a user ask for, and see, the protocol version? | A request option to prefer or require a version. The negotiated version on the response. | Open |
| H3 ★ | What is the API for streaming a response? | (a) Keep `on_data`. (b) A response body that can be read in chunks. Decide what middleware that reads the body (JSON, `raise_error`, logger) does with a streamed response. | Open |
| H4 ★ | What is the contract for streaming a request body? | Which objects are accepted (`#read`, `#each`), and whether a request and its response can stream at the same time. See #1554. | Open |
| H5 ★ | What replaces `in_parallel` and the parallel manager? | HTTP/2 multiplexes requests on one connection. See #805, #1381 and the legacy path in `Connection#in_parallel`. | Open |
| H6 ★ | Do connections become persistent and pooled in core? | HTTP/2 needs a connection that lives longer than one request. See #1024 and the parked #1006 and #1061. | Open |
| H7 ★ | How are header names and repeated headers represented? | `Utils::Headers` capitalizes names (`Content-Type`) and joins repeated values with a comma (#1120). That loses `Set-Cookie` values, which RFC 9110 §5.3 says can't be combined (#1818, B-16). HTTP/2 names are lowercase. | Open |
| H8 | What do we do with what HTTP/2 lacks or adds? | `reason_phrase` does not exist in HTTP/2. Trailers do. Is HTTP/3 in scope? | Open |

## B: Breaking changes

Each row of [`breaking-changes.md`](breaking-changes.md) is its own decision. They can be discussed in batches.

| ID | Question | Options | Status |
|----|----------|---------|--------|
| B1 | What is the last day to add a breaking change to 3.0? | For example: the first beta. | Open |

## T: Types

| ID | Question | Options | Status |
|----|----------|---------|--------|
| T1 | What does "strict" mean for 3.0, beyond #1759? | Every file `typed: strict`. No `T.untyped` in the public API. Steep passing in CI. | Open |
| T2 | Which APIs do we change because they cannot be typed well? | For example the URI parser that can return anything (#1487), and the legacy `Faraday::Options` Struct. | Open |
| T3 | Do the official adapters and middleware ship signatures too? | — | Open |

## U: Upgrade tooling

| ID | Question | Options | Status |
|----|----------|---------|--------|
| U1 ★ | What do we ship? | (a) AI skills or plugins only. (b) RuboCop cops with autocorrection for what can be rewritten safely, and a skill that runs them and handles the rest. | Open |
| U2 | Which AI tools do we support? | One vendor's skill or plugin format, or an upgrade guide that any agent can follow, or both. | Open |
| U3 | Where does it live and how is it installed? | This repository, or its own. | Open |
| U4 | Does it also upgrade third-party adapters and middleware to the new specs? | — | Open |
| U5 | How do we test it? | Run it on the gems that depend on Faraday, as we tested the options classes on the top 100 for 2.16. | Open |

## P: Pull requests to dependents

| ID | Question | Options | Status |
|----|----------|---------|--------|
| P1 ★ | Which projects get a pull request? | (a) Only projects that opt in. (b) A list we choose, such as the most downloaded gems that depend on Faraday. (c) Every public dependent. Unrequested pull requests in bulk can be seen as spam. | Open |
| P2 | What is in the pull request? | The dependency constraint, the code changes, and proof that the tests pass on 2.x and 3.x. | Open |
| P3 | Who opens them, and how fast? | A bot account or a maintainer's. A limit per day. What happens when a project says no. | Open |
| P4 | When do we start? | At the first beta or at the release candidate. | Open |
