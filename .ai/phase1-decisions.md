# Phase 1 of #1759: decision log

Decisions taken while delivering Phase 1 (Sorbet) of
https://github.com/lostisland/faraday/issues/1759 on the `typecheck` branch.
Each entry says what was decided, why, what it costs, and how to reverse it.
Entries marked **(you)** are decisions you made; all others are mine and are open to revisit.

This file lives only on the session branch `claude/elegant-maxwell-2sl0a3`. It is not part of
`typecheck` and is not meant to be merged.

Status column: `merged` = in `typecheck`; `open` = in an open PR; `pending` = not settled yet.

## 1. Policy

| # | Decision | Why | Status |
|---|---|---|---|
| 1.1 | **(you)** SemVer covers runtime behaviour only. A signature may get more accurate or stricter in a minor or patch release when it only describes what the code already does; such changes are listed in the release notes. | A stricter signature can break a user's type check without breaking their code. | docs PR (in progress) |
| 1.2 | **(you)** `# @override` is registered with YARD in `.yardopts` (hidden tag). | Sorbet needs the comment; YARD warned about an unknown tag. | merged (#1766) |
| 1.3 | **(you)** `sorbet.org` added to the environment's network allowlist. | Sub-agents read the Sorbet docs instead of guessing syntax. | done |
| 1.4 | No behaviour change in any Phase 1 PR. Every PR keeps the specs green and the allocation benchmark counts identical. Latent bugs found by typing are reported, not fixed (section 6). | Typing must be safe to merge into a release line. | all PRs |

## 2. Types of the public API (what users' type checks see)

General rule: a signature is a promise to users. It describes what the code accepts and returns
today. When in doubt it is wider, never narrower, because a too strict signature makes working
user code fail the type check.

| # | Decision | Why | Cost / how to reverse | Status |
|---|---|---|---|---|
| 2.1 | **Nil rule.** Request-side readers are not nilable when Faraday always sets the value before user code sees the object: `Env#method`, `#url`, `#request`, `#request_headers`, `#ssl`; `Request#http_method`, `#params`, `#headers`, `#options`; `Response#env`, `#headers`. Response-side readers are nilable: `Env#status`, `#response_headers`, `#reason_phrase`, `#response`; `Response#status`, `#reason_phrase`, `#url`. `Request#path` and all options members are nilable. | Typed middleware does `env.url.host` and `req.headers['X'] = ...` everywhere; nilable types would make all of it fail. Response values really are `nil` before the adapter answers. | An `Env` or `Request` built by hand can hold `nil` where the signature says otherwise (documented in YARD). Reverse: add `?` to the readers. | merged (#1766, #1770) |
| 2.2 | URL parameters are `(String \| URI::Generic)?`. | That is what the specs and docs pass. | Objects of a custom URI parser (Addressable) work at runtime but are rejected by the type check. Reverse: widen to `untyped`. | merged (#1770) |
| 2.3 | `Response#headers` is `Hash[untyped, untyped]`, not `Hash[String, untyped]`. | `response.headers[:content_type]` works (a `Utils::Headers` finds a header by Symbol) and must type-check. | Users get no key checking. | merged (#1770) |
| 2.4 | Duck types are `untyped`: the app (`#call`), loggers, instrumenters, formatters, `params_encoder`, inputs that only need `#to_hash`. | The RBS-comment dialect has no interfaces. | No checking on these values. Phase 2 (RBS) could add interfaces. | merged |
| 2.5 | `Connection#options` (two call shapes), `Error#response`, `Middleware#options`, `lookup_middleware` and `RackBuilder::Handler#klass` are `untyped`. | No overloads in `.rb` files; the stored values are whatever the caller or a third-party gem passes. | No checking on these values. | merged (#1768, #1770) |
| 2.6 | Writers and parameters are as wide as the code: header writers accept a plain `Hash`; `proxy=` accepts String, URI, Hash, `ProxyOptions`, nil; timeouts are `Numeric?`; `client_cert` may be an Array; `adapter` accepts a String; `register_middleware` takes any keyword values. | Specs and docs pass all of these. | None for users. | merged |
| 2.7 | Test adapter: the stub block is required by the signature and returns `Array[untyped]`. A stored proc passed with `&` must take both parameters (a literal block may take fewer). | A stub without a block raises when it matches (section 6). A block signature has a fixed arity. | `stubs.get('/x', &one_arg_proc)` fails the type check although it runs. | merged (#1769) |
| 2.8 | `Request#http_method` is `Symbol`; `dup` returns `self`; `Adapter.supports_parallel?` returns `bool?`. | What the code returns. | None. | merged |
| 2.9 | `Env::StatusesWithoutBody` and `Env::MethodsWithBodies` are `Set[untyped]`; `SuccessfulStatuses` is `Range[Integer]`; the `COERCIONS` constants are `Hash[Symbol, untyped]`. | Users call `include?(env.status)` with a nilable status, and `include?("post")` works at runtime. | A `COERCIONS['ssl']` (String key) lookup fails the type check; very unlikely in user code. | merged (#1772) |
| 2.12 | `RaiseError::ClientErrorStatusesWithCustomExceptions` is `Hash[untyped, untyped]`; `Connection::METHODS` is `Set[untyped]`. Same rule as 2.9: a constant that users may query with a nilable or String value gets an open type. | A precise type (`Hash[Integer, Class[ClientError]]`) made `[]`/`key?` with a nilable status a type error, and needed a cast and an extra local in `on_complete`. | Users get no checking on these constants. | merged (#1775), open (#1776) |
| 2.10 | Not used anywhere: type aliases, new generic classes, `@final`, `@sealed`, `@interface`, literal types. `@abstract` only on `OptionsLike`. | They restrict users who subclass Faraday classes, or are not proven to survive the export to users' RBI files. | Some types are less precise. | all PRs |
| 2.11 | `# @requires_ancestor:` only names what every third-party includer really is (`Kernel`, `Module`), never "the one class in `lib/` that includes me". | A false requirement makes third-party code fail the type check. | A few calls go through `__send__` instead (3.3). | merged (#1767) |

## 3. Code edits made so Sorbet can follow the code (performance and compatibility)

| # | Decision | Why | Cost / how to reverse | Status |
|---|---|---|---|---|
| 3.1 | Methods that forward with `...` are not rewritten to `*args, **kwargs, &block`. They stay unsigned, or forward through `untyped_self.__send__(:name, x, ...)`. | The rewrite allocates more per call. `__send__` keeps the same dispatch (private methods included) and the same allocation counts. | `rack_builder.rb` cannot reach `typed: strict` (4.1). | merged (#1768) |
| 3.2 | No hoisting or reordering of reads to please Sorbet: one local per use keeps the original evaluation order and number of reader calls. | A reader may be overridden by a subclass or have side effects; the count is observable. | A few more local variables in the code. | merged |
| 3.3 | Calls Sorbet cannot see (hooks only subclasses define, private methods of the extender) use `__send__`, never `send`; constants that subclasses override are read with `const_get`. | A subclass can define its own `send`; Sorbet rejects `self.class::X`. | Slightly less readable. | merged |
| 3.4 | `typed: strict`: an instance variable is declared only by annotating an assignment that already exists. No assignment is ever added to `initialize`. | A new assignment changes `instance_variables`, `inspect`, `Marshal.dump` and object shapes. | Some variables are declared nilable or `untyped`. | merged (#1771, #1772), open |
| 3.5 | `Env#method=`, `#url=`, `#request=`, `#ssl=` become `attr_reader` + `def x=(value)` (were `attr_accessor`). | In strict mode the variable must be declared, and it is `untyped` (nil on an Env built by hand). An `attr_writer` would take that type and accept any value; the `def` keeps the writer typed. | About 5 ns more per writer call on the interpreter (measured by the reviewer, about 0.08% of a request), no allocation. `Method#parameters` now names the parameter. Reverse: `attr_writer` typed `untyped`, losing the check on `env.method = nil`. | merged (#1772) |
| 3.6 | `Adapter::Parallelism#supports_parallel=` becomes a `def` (was `attr_writer`). | Same reason as 3.5. It runs at class-definition time only. | One more backtrace frame if the setter raises. | merged (#1774) |
| 3.8 | `Faraday.root_path=`, `lib_path=`, `ignore_env_proxy=`, `default_adapter_options=` become `attr_reader` + `def x=(value)` (were `attr_accessor`), same reason as 3.5. | Keeps the writers typed under strict mode. | About 10 ns more per writer call (65 to 75 ns, measured by the reviewer). They run when the library is loaded, not on a request. | open (#1776) |
| 3.9 | In the class body of `Request::UrlEncoded`, `self.mime_type = '...'` became `@mime_type = '...'`. | Strict mode only takes the declaration on an assignment to the variable; it sets the same class-level variable. | None measured; a user who redefined `UrlEncoded.mime_type=` before the file loads would no longer see that first call (not realistic). | merged (#1775) |
| 3.10 | `Connection#url_prefix=`: the chained `uri = @url_prefix = ...` is split into two statements. | Sorbet takes a declaration from a single assignment only. | None: same allocations, timing within noise. | open (#1776) |
| 3.11 | Instance variables are `untyped` where the reader is precise but strict mode cannot take a precise declaration without a cast or a code edit (`Connection@builder`, `@url_prefix`, `Response@env`, the `Faraday` module variables). | Declarations outside `initialize` must be nilable or `untyped`, and the readers stay non-nilable (2.1). A custom builder class is also allowed. | Less checking inside Faraday's own code; nothing changes for users. | open (#1776) |
| 3.7 | `Metrics/ClassLength` Max raised to 252 in `.rubocop_todo.yml` rather than an inline disable in `connection.rb`. | Signature comments made `Connection` longer; no code was added. | None. | merged (#1770) |

## 4. Files that stay at `typed: true` (not `strict`)

Each has a comment under the sigil that names the blocking error.

| # | File | Why it cannot be strict without a cost |
|---|---|---|
| 4.1 | `lib/faraday/rack_builder.rb` | Seven methods forward with `...`, which cannot be signed (errors 7017/3552); see 3.1. |
| 4.2 | `lib/faraday/options.rb` | Subclass of `Struct`: strict wants the type member re-declared (5036), which would make `Faraday::Options` generic for users. |
| 4.3 | `lib/faraday/utils/headers.rb`, `utils/params_hash.rb` | Subclasses of `Hash`: same as 4.2. |
| 4.5 | `lib/faraday/middleware_registry.rb` | Strict wants `Module[untyped]` in two public signatures (5046). Tapioca exports it as `T::Module[T.untyped]`, which Sorbet understands only from 0.6.12698 (November 2025) and the `rbi` gem emits only from 0.3.8. Tested in scratch apps: with Tapioca 0.17.0 and the oldest Sorbet it allows, users silently get these two methods with no signature. I kept the bare `Module` (works everywhere) and the `true` sigil rather than typing the values `untyped`. The strict declarations are in, so the file is one sigil away. Revisit when the minimum Sorbet is 0.6.12698 or later. (#1774) |
| 4.4 | `lib/faraday/encoders/nested_params_encoder.rb` | A mixin reads instance variables of its extender (6002). I declined a rewrite with `instance_variable_get`: it is slower and changes code only for the checker. |

## 5. Process

| # | Decision | Why |
|---|---|---|
| 5.1 | One PR per file group, run in parallel: 5 annotation PRs, 5 strict PRs, gem check, docs. Each PR is reviewed by two parallel reviewers (Standards and Spec, per the code-review skill), fixed, and squash-merged into `typecheck` only with green CI. | Speed; disjoint files avoid conflicts. |
| 5.2 | Sub-agents may not edit `.ai/guidelines.md` or `CONTRIBUTING.md`; their proposed text is collected and added once by the docs PR. | These shared files conflict easily. |
| 5.3 | Small review fixes (a comment, one type) I commit myself instead of starting a sub-agent. | Cheaper and faster than a fix round. |
| 5.4 | Before merging, a branch is merged with the current `typecheck` and re-checked when newer base commits could interact with it. | A green PR can still break the base after another merge. |
| 5.5 | The docs PR also fixes two documentation errors found by type-checking the documented examples (section 6). | They are docs, and the examples would not type-check. |

## 6. Found but not fixed (for you)

Latent bugs (runtime behaviour, so out of scope here):
- `conn.path_prefix = nil` is accepted, then the next request with a URL raises `NoMethodError`.
- `Faraday.new(url, nil)` raises `NoMethodError` (`nil.each`); `Connection.new(url, nil)` works.
- `stubs.get('/x')` without a block registers a stub that raises `NoMethodError` when it matches.
- An `Authorization` `type` with an incompatible encoding raises `NoMethodError` (`nil.zero?`).
- A test-adapter `Stub` with a plain Hash for headers fails in strict mode (`Hash#equivalent?`).

Documentation errors (being fixed in the docs PR):
- `docs/adapters/custom/index.md` calls `connection do |conn|` without `env`.
- `docs/adapters/test-adapter.md` says `Faraday::Test::Stubs::NotFound` (it is `Faraday::Adapter::Test::Stubs::NotFound`).

YARD and the type comments:
- YARD shows every `#:` signature line as the last line of the method's description (so since the first signature PR), and a trailing `#: Type` on a constant with no doc comment becomes a docstring. #1776 gives those constants a real description; the signature lines in method descriptions remain. This is the reason for the YARD follow-up below.

Follow-up outside Phase 1:
- YARD does not understand the RBS comments; you suggested replacing it with a tool that does. Queued as a suggested task.

## 7. Not settled yet

| # | Question | State |
|---|---|---|
| 7.2 | **`Faraday::Utils` module functions come out untyped for users.** `Utils` uses `module_function`; the gem check found that Tapioca exports the singleton methods (`Faraday::Utils.escape`, `.build_query`, `.parse_query`, `.deep_merge`...) with no signature, so `Faraday::Utils.escape(42)` is not reported. Inside the repo Sorbet checks them fine. `extend self` would fix it but makes the instance methods public (a behaviour change), so I will not do it without you. | A reviewer is testing fixes that do not change behaviour (for example shipping a small `rbi/` file in the gem). If none is cheap, it becomes a documented known limit and a follow-up for you to decide. |
| 7.3 | Aliases and `def_delegators` come out untyped for users (`Connection#use/#request/#response/#adapter`, `Headers#update/#key?/#store`, `ProxyOptions#host`). No false errors, only no checking. | Being verified; expected outcome is a documented known limit. |
| 7.4 | The CI gem check runs only the locked Tapioca/Sorbet, not the stated minimum (Tapioca 0.17). | A reviewer is assessing whether a cheap "minimum versions" leg is feasible. |
| 7.1 | Should the docs state a minimum Sorbet version, not only a minimum Tapioca version? | Tested: `T::Class[...]` (used for `Class[untyped]`) works with every Sorbet that Tapioca 0.17 allows (0.5.11088 and later), and `T::Module[...]` is not used (see 4.5). So Tapioca 0.17 remains the only stated minimum unless the gem check in CI shows otherwise. |
