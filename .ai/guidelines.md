# Faraday-Specific AI Agent Guidelines

## Purpose
These guidelines ensure all AI agents (Copilot, Claude, Cursor, etc.) contribute code that is consistent with the conventions and patterns used in the Faraday codebase. Agents must:
- Read these guidelines before any work.
- Suggest updates whenever conventions change or new patterns emerge, keeping this document up to date.

## Code Style & Structure
- **Do not include basic Ruby or RSpec tips**—assume agents know the language, RuboCop, and test basics.
- Use the established Faraday directory structure (`lib/faraday/` for main code, `spec/faraday/` for tests).
- Classes and files must use descriptive, conventional Ruby names (e.g., `Faraday::MyAdapter` in `lib/faraday/my_adapter.rb`).

## Middleware Implementation
- All middleware must inherit from `Faraday::Middleware`.
- Use a `DEFAULT_OPTIONS` constant for configuration defaults. Validate options via `validate_default_options` if needed.
- Middleware should implement any of: `on_request`, `on_complete`, and `on_error` as needed. Only add hooks required for your logic.
- Register middleware via `Faraday::Middleware.register_middleware your_key: YourClass`. Use clear, unique keys.
- Prefer stateless middleware. Store state only in the `env` hash or local variables.

## Adapter Patterns
- Adapters must extend `Faraday::MiddlewareRegistry` and register themselves.
- If providing parallel support, include the `Parallelism` module and set `supports_parallel = true`.
- Implement required methods (`build_connection`, `close`, etc.) as seen in existing adapters.
- Keep each adapter in its own file under `lib/faraday/adapter/`.

## Testing
- All code must be tested with RSpec. Use shared examples for adapters/middleware where applicable (see `spec/support`).
- When testing middleware, use doubles for `app` and verify correct invocation of hooks.
- Use HTTP test helpers and stubs, not real network calls (the only exception is `spec/integration/`, see below).
- Follow the project's test organization and naming conventions.
- Run the unit tests with `bundle exec rake`: it excludes `spec/integration/`, which needs service containers.

### Integration Tests
Specs under `spec/integration/` exercise the Options classes (`RequestOptions`, `SSLOptions`, `ProxyOptions`, `ConnectionOptions`, `Env`) with real HTTP requests, to catch behavior changes when the options are refactored (see `docs/options-detach-plan.md`). Details for humans are in `.github/CONTRIBUTING.md`.
- One file per class in `spec/integration/options/<name>_integration_spec.rb`. Files in `spec/integration/` are automatically tagged `type: :integration`, which includes `Faraday::IntegrationHelpers` and disables WebMock. Never add `type: :integration` explicitly to the spec files.
- Run them with `bin/integration-tests [rspec args]` (needs Docker), which starts the same service containers as `.github/workflows/integration-tests.yml`. Specs that only need httpbin can run with `HTTPBIN_URL=... COVERAGE=false bundle exec rspec spec/integration`. `act` cannot run the workflow.
- Off-the-shelf servers run as **service containers** in the workflow's container job (`httpbin`, and the mitmproxy forward proxies `proxy` and `auth-proxy`), reached by service name through `HTTPBIN_URL`, `PROXY_URL` and `AUTH_PROXY_URL` (defined in `spec/support/integration_helper.rb`). Service containers can't be built from the repository, so avoid scenarios needing custom images. When adding or changing one, also update the readiness checks in the workflow and `bin/integration-tests`.
- Anything needing per-run configuration is an in-process helper in `spec/support/integration/` (e.g. `TestPKI` and `TLSServer` for TLS and mutual TLS). Start it in `before(:context)` and stop it in `after(:context)`. Do not implement servers we would have to maintain (such as a proxy) when a service container can do the job, and never commit certificates or keys.
- Assert on what the server saw (httpbin echoes requests; `TLSServer` echoes the client certificate and address), through real requests rather than Faraday internals. Examples must be independent and idempotent, and run within the 30s timeout the helper applies.
- Unit tests stay in `spec/faraday/`; integration tests complement them and must not replace them.

## Options Classes
- Faraday's options classes are `ConnectionOptions`, `RequestOptions`, `SSLOptions`, `ProxyOptions` (configuration), `Env` (the state of one request, passed through the middleware stack) and `Request::Instrumentation::Options`. All of them inherit from `Faraday::BaseOptions`; the legacy `Faraday::Options` (a Struct) is kept only for third-party subclasses.
- New options classes inherit from `Faraday::BaseOptions` (see `docs/customization/custom-options.md` and `docs/options-detach-plan.md`). Do not subclass the legacy `Faraday::Options` (a Struct) for new code.
- Define `MEMBERS` (symbols, each with a public reader and writer) and optionally `COERCIONS` (`Class` => `.from(value)`, `Proc` => `.call(value)`). `new`, `update`, `merge!` and `to_hash` read and write members only through the public accessors, so overrides are honored. `deep_dup` is the exception: it works like `dup` and then deep-copies the `@<member>` instance variables (a subclass with other mutable state copies it in `initialize_copy`).
- `nil` values never overwrite (`new`, `update`, `merge!`), `false` does. Keys may be strings or symbols. Unknown keys raise `NoMethodError`, like `Faraday::Options`.
- `merge!` deep-merges nested hashes and options; `merge`/`deep_dup` share no nested objects with the original. An attribute holding an options object needs a `COERCIONS` entry to become one again when it is built from a `to_hash` hash.
- Classes converted from `Faraday::Options` (`ProxyOptions`, `RequestOptions`, `SSLOptions`) include `Faraday::StructCompat`, which keeps only the Struct-style methods adapters, middleware and API clients still use (`[]`, `[]=`, `fetch`, `key?`), e.g. `env[:request][:proxy][:uri]`, `env[:ssl].fetch(:verify, true)` or `conn.options[:timeout] = 5`, because official adapters support every 2.x release. For the same reason `BaseOptions` keeps the deprecated `to_h`, `empty?` and class method `members`. It is slated for removal in 3.0: new classes must not include it, and new code should use accessors. `ConnectionOptions` does not include it, because no adapter or middleware reads it with the Struct API. `Env` does not include it either: it defines its own hash-like API (`[]`, `[]=` with custom members and the `body` key, `delete`, `dig`), which middleware uses. Like the legacy Struct, `Env#to_hash` keeps nested options objects, and `Env#merge!` deep-merges only the coerced members.
- `Faraday::Options` and `BaseOptions` both include the marker module `Faraday::OptionsLike`. In `Faraday::Utils`, check `OptionsLike`, never `Options`.
- `OptionsLike` declares `to_hash` and `deep_dup` abstract (`def to_hash = super`), so every includer must implement both. An implementation in the including class comes before the module in the ancestors; one in a superclass comes after it and is reached because the abstract method forwards with `super`. A bare includer gets `NoMethodError`.
- Read the members through `self.class.member_names` (and the coercions through `self.class.coercions`), never `self.class::MEMBERS`: Sorbet rejects dynamic constant references. The class methods return the frozen constants without copying, so they are fine on hot paths; `.members` returns a copy and is deprecated.

## Performance Checks
- `bench/cases.rb` lists the hot paths (building a connection, a request through the test adapter, options copies, query encoding). Add a case when you add or change a hot path. Cases must use only the public API of the last release, because `bench:compare` runs them on the base version too.
- `bundle exec rake bench:allocations` fails when a case allocates more objects per call than `bench/allocations.yml` says. CI runs it on the Ruby version recorded in that file. When an increase is intended, run `bundle exec rake bench:allocations:update` and commit the new baseline, so the review shows the cost.
- Building a connection with a URL reads the proxy environment variables, so the counts are only comparable with them unset. In a sandbox that sets them (such as Claude Code cloud sessions), run `env -u HTTP_PROXY -u HTTPS_PROXY -u http_proxy -u https_proxy -u NO_PROXY -u no_proxy bundle exec rake bench:allocations`.
- `bundle exec rake 'bench:compare[ref]'` times this checkout against a git ref in alternate rounds. Timings are noisy, so it only warns (the Benchmark workflow runs it on pull requests). Never assert on timings in specs.

## Type Checking
- Faraday is type-checked with Sorbet, with no runtime dependency: signatures are RBS comments (`#:`) in `lib/`, never `sig {}` blocks, `T::Sig` or `sorbet-runtime`. The plan is in #1759.
- Write signatures in the dialect Sorbet reads (https://sorbet.org/docs/rbs-support): `#: (String url) -> Response` on the line above `def`, and `#: String?` on the line above an `attr_*` (not after it). Methods that `yield` need an explicit `&block` parameter to declare the block type.
- Run the tools with `BUNDLE_GEMFILE=typecheck/Gemfile` (they need Ruby >= 3.3), see the "Type Checking" section of `.github/CONTRIBUTING.md`. `typecheck/Gemfile` lists the runtime dependencies of `faraday.gemspec`: keep them in sync.
- Do not use `Struct.new(...) do ... end` (or `Faraday::Options.new(...) do ... end`) in `lib/`: Sorbet cannot see the methods defined in the block. Write a normal class with `attr_accessor`s, like `Request` and `Adapter::Test::Stub`. Faraday itself uses only `==`, `eql?` and `hash` of the Struct methods they had (`Stubs#match` needs the equality). `Request` also keeps `to_h` and the deprecated `.members` for compatibility, see `UPGRADING.md`; new code should not call them.
- Write code Sorbet can follow: explicit `def`s for the HTTP verbs (no `class_eval` with a string, no `define_method` loops), an explicit `&block` parameter on every method that uses `yield` or `block_given?` (keep `yield`, `block.call` allocates a `Proc`), no dynamic constant references (`self.class::X`), and `URI::Generic` rather than the `URI` module in `case`/`when`. To see what Sorbet makes of a file that has no `# typed:` sigil yet, put `# typed: true` at its top and run `srb tc`.
- Abstract methods use the RBS comment form: `# @abstract` alone on its line (text after it silently disables it), on the module (or class) and on each method, then a `#:` signature, and the body `= super`. A `#:` signature needs a `# typed:` sigil in its file. RuboCop's `Lint/UselessMethodDefinition` is excluded for those files in `.rubocop.yml`.
- `sorbet/rbi/gems/` is generated by `tapioca gem`: never edit it. Declare constants of optional gems in `sorbet/rbi/shims/`.
- `ruby typecheck/user_check/run` (CI job "typecheck as a user") builds the gem and type-checks sample code against the RBI that Tapioca makes from it, as a user's project would. When you add or change a public signature, add a sample to `typecheck/user_check/`: `valid/` for documented usage (it must have no error), `invalid/` for the mistake the signature catches (each wrong line carries `# error: <code> [message]`). If a valid sample fails, the signature is too strict: fix it, never weaken the sample. Samples are plain user code (`# typed: true` or `strict`), checked with no flag for RBS comments: users write `sig {}` (`extend T::Sig`) in their own code, and must not need a flag for Faraday's signatures. A new signature form that the export could lose (a new kind of `#:` comment) also gets a line in `typecheck/user_check/check_rbi.rb`. A note on why a file stays at `typed: true` goes at the end of the file: Tapioca copies the comments above a class into the RBI, even after a blank line.

## Documentation
- All new public APIs must be documented with YARD-style comments.
- Update README, changelog, or docs/ as needed for significant features or user-facing changes.
- Document any new middleware or adapter in the docs folder if it is a user-facing extension.

## Agentic Workflows
- `.github/workflows/*.md` files (`issue-triage.md`, `pr-review.md`) are [GitHub Agentic Workflows](https://github.github.com/gh-aw/). GitHub runs only the compiled `*.lock.yml` next to each one: after changing a `.md` workflow, run `gh aw compile` (the `gh-aw` CLI extension) and commit both files. Never edit a `.lock.yml` by hand.
- The agent gets read-only permissions and writes to GitHub only through `safe-outputs`. Keep the allowed outputs and their `max` as narrow as the task needs.
- Most pull requests come from forks, whose `pull_request` runs get no secrets, so PR workflows use a comment command (`/review`) that maintainers trigger.

## Contribution Workflow
- Follow branch naming and PR guidelines from CONTRIBUTING.md.
- All new features and bugfixes must include relevant tests and documentation.
- Ensure inclusive language.

---

## Self-Maintaining Guidelines
AI agents are responsible for:
- Reading these guidelines before suggesting or making changes.
- Updating this document whenever code conventions change.
- Proposing improvements if they identify code patterns not reflected here.

---

*Keep this file current and aligned with the real conventions and architecture of the Faraday codebase.*