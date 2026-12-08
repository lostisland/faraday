# Phase 1 of #1759: decision log

Decisions taken while delivering Phase 1 (Sorbet) of
https://github.com/lostisland/faraday/issues/1759 on the `typecheck` branch.
Each entry says what was decided, why, what it costs, and how to reverse it.
Entries marked **(you)** are decisions you made; all others are mine and are open to revisit.

This file lives only on the session branch `claude/elegant-maxwell-2sl0a3`. It is not part of
`typecheck` and is not meant to be merged.

Status column: `merged` = in `typecheck`. Sections 1 to 8 describe what was merged before the review; with the review rounds of section 9 merged too, `typecheck` is at `097a74e`. This work never pushed to `main`.
Section 9 is the review rounds of 2026-12-06 and 2026-12-07: your changes to these decisions, and the three pull requests that apply them (#1781, #1782, #1784, all merged). Rows that the review changed say so in their Status column.

## What was merged into `typecheck`

| Phase 1 item | Pull requests |
|---|---|
| Refactor where Sorbet cannot follow the code | #1765 |
| Convert the last Struct classes | #1764 |
| Annotate the public API | #1766 (options classes, `Env`), #1770 (`Faraday`, `Connection`, `Request`, `Response`) |
| Annotate the middleware and adapter API | #1767 (`Utils`, `Headers`, `ParamsHash`, encoders), #1768 (`Middleware`, `Adapter`, `RackBuilder`, registries, errors), #1769 (built-in middleware, test adapter) |
| Raise files to `typed: strict` | #1771, #1772, #1774, #1775, #1776: 30 files are strict, 6 stay at `typed: true` (section 4) |
| Check the gem as a user would, in CI | #1773 |
| Document it; decide what SemVer covers | #1777 |

Checked on the final tip: 1176 unit examples pass, RuboCop and yard-junk are clean, `srb tc` reports no errors, the allocation benchmark counts are identical to `main`'s baseline, and the user-side check exports 545 signatures with all samples behaving as expected.

## 1. Policy

| # | Decision | Why | Status |
|---|---|---|---|
| 1.1 | **(you)** SemVer covers runtime behaviour only. A signature may get more accurate or stricter in a minor or patch release when it only describes what the code already does; such changes are listed in the release notes. | A stricter signature can break a user's type check without breaking their code. | merged (#1777) |
| 1.2 | **(you)** `# @override` is registered with YARD in `.yardopts` (hidden tag). | Sorbet needs the comment; YARD warned about an unknown tag. | merged (#1766) |
| 1.3 | **(you)** `sorbet.org` added to the environment's network allowlist. | Sub-agents read the Sorbet docs instead of guessing syntax. | done |
| 1.4 | No behaviour change in any Phase 1 PR. Every PR keeps the specs green and the allocation benchmark counts identical. Latent bugs found by typing are reported, not fixed (section 6). | Typing must be safe to merge into a release line. | all PRs |
| 1.5 | **(you, 2026-12-06)** "No runtime change" means no change of behaviour. Writing a `def_delegator` or an alias as a `def`, or `extend self` instead of `module_function`, is fine when it improves the typing. | I had read the rule as "no code edit that is not needed", which left methods untyped. | section 9 |
| 1.6 | **(you, 2026-12-06)** What RBS comments can type is typed with comments. A hand-written `rbi/faraday.rbi` shipped in the gem is an accepted fallback for the rest. Interfaces may exist at runtime, as long as the gem does not depend on `sorbet-runtime`. | Lets third-party gems type their middleware and adapters. | section 9 |

## 2. Types of the public API (what users' type checks see)

General rule: a signature is a promise to users. It describes what the code accepts and returns
today. When in doubt it is wider, never narrower, because a too strict signature makes working
user code fail the type check.

| # | Decision | Why | Cost / how to reverse | Status |
|---|---|---|---|---|
| 2.1 | **Nil rule.** Request-side readers are not nilable when Faraday always sets the value before user code sees the object: `Env#method`, `#url`, `#request`, `#request_headers`, `#ssl`; `Request#http_method`, `#params`, `#headers`, `#options`; `Response#env`, `#headers`. Response-side readers are nilable: `Env#status`, `#response_headers`, `#reason_phrase`, `#response`; `Response#status`, `#reason_phrase`, `#url`. `Request#path` and all options members are nilable. | Typed middleware does `env.url.host` and `req.headers['X'] = ...` everywhere; nilable types would make all of it fail. Response values really are `nil` before the adapter answers. | An `Env` or `Request` built by hand can hold `nil` where the signature says otherwise (documented in YARD). Reverse: add `?` to the readers. | merged (#1766, #1770) |
| 2.2 | URL parameters are `(String \| URI::Generic)?`. | That is what the specs and docs pass. | Objects of a custom URI parser (Addressable) work at runtime but are rejected by the type check. Reverse: widen to `untyped`. | merged (#1770) |
| 2.3 | `Response#headers` is `Hash[untyped, untyped]`, not `Hash[String, untyped]`. | `response.headers[:content_type]` works (a `Utils::Headers` finds a header by Symbol) and must type-check. | Users get no key checking. | merged (#1770); **changed by the review**: `Utils::Headers` fixes its key type to `String` and `Response#headers` returns it (9.1, #1781) |
| 2.4 | Duck types are `untyped`: the app (`#call`), loggers, instrumenters, formatters, `params_encoder`, inputs that only need `#to_hash`. | The RBS-comment dialect has no interfaces. | No checking on these values. Phase 2 (RBS) could add interfaces. | merged; my reason was wrong (the dialect has `@interface`, what is missing is structural typing); see 9.6 |
| 2.5 | `Connection#options` (two call shapes), `Error#response`, `Middleware#options`, `lookup_middleware` and `RackBuilder::Handler#klass` are `untyped`. | No overloads in `.rb` files; the stored values are whatever the caller or a third-party gem passes. | No checking on these values. | merged (#1768, #1770) |
| 2.6 | Writers and parameters are as wide as the code: header writers accept a plain `Hash`; `proxy=` accepts String, URI, Hash, `ProxyOptions`, nil; timeouts are `Numeric?`; `client_cert` may be an Array; `adapter` accepts a String; `register_middleware` takes any keyword values. | Specs and docs pass all of these. | None for users. | merged |
| 2.7 | Test adapter: the stub block is required by the signature and returns `Array[untyped]`. A stored proc passed with `&` must take both parameters (a literal block may take fewer). | A stub without a block raises when it matches (section 6). A block signature has a fixed arity. | `stubs.get('/x', &one_arg_proc)` fails the type check although it runs. | merged (#1769) |
| 2.8 | `Request#http_method` is `Symbol`; `dup` returns `self`; `Adapter.supports_parallel?` returns `bool?`. | What the code returns. | None. | merged |
| 2.9 | `Env::StatusesWithoutBody` and `Env::MethodsWithBodies` are `Set[untyped]`; `SuccessfulStatuses` is `Range[Integer]`; the `COERCIONS` constants are `Hash[Symbol, untyped]`. | Users call `include?(env.status)` with a nilable status, and `include?("post")` works at runtime. | A `COERCIONS['ssl']` (String key) lookup fails the type check; very unlikely in user code. | merged (#1772); **changed by the review**: `Set[Integer]` and `Set[Symbol]` (9.1, #1781) |
| 2.12 | `RaiseError::ClientErrorStatusesWithCustomExceptions` is `Hash[untyped, untyped]`; `Connection::METHODS` is `Set[untyped]`. Same rule as 2.9: a constant that users may query with a nilable or String value gets an open type. | A precise type (`Hash[Integer, Class[ClientError]]`) made `[]`/`key?` with a nilable status a type error, and needed a cast and an extra local in `on_complete`. | Users get no checking on these constants. | merged (#1775, #1776); **changed by the review**: precise types (9.1, #1781). My reason was wrong: users never see the type of a constant (9.3) |
| 2.10 | Not used anywhere: type aliases, new generic classes, `@final`, `@sealed`, `@interface`, literal types. `@abstract` only on `OptionsLike`. | They restrict users who subclass Faraday classes, or are not proven to survive the export to users' RBI files. | Some types are less precise. | all PRs; **changed by the review**: fixed type members are used on `Utils::Headers` (9.1) |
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
| 3.8 | `Faraday.root_path=`, `lib_path=`, `ignore_env_proxy=`, `default_adapter_options=` become `attr_reader` + `def x=(value)` (were `attr_accessor`), same reason as 3.5. | Keeps the writers typed under strict mode. | About 10 ns more per writer call (65 to 75 ns, measured by the reviewer). They run when the library is loaded, not on a request. | merged (#1776) |
| 3.9 | In the class body of `Request::UrlEncoded`, `self.mime_type = '...'` became `@mime_type = '...'`. | Strict mode only takes the declaration on an assignment to the variable; it sets the same class-level variable. | None measured; a user who redefined `UrlEncoded.mime_type=` before the file loads would no longer see that first call (not realistic). | merged (#1775) |
| 3.10 | `Connection#url_prefix=`: the chained `uri = @url_prefix = ...` is split into two statements. | Sorbet takes a declaration from a single assignment only. | None: same allocations, timing within noise. | merged (#1776) |
| 3.11 | Instance variables are `untyped` where the reader is precise but strict mode cannot take a precise declaration without a cast or a code edit (`Connection@builder`, `@url_prefix`, `Response@env`, the `Faraday` module variables). | Declarations outside `initialize` must be nilable or `untyped`, and the readers stay non-nilable (2.1). A custom builder class is also allowed. | Less checking inside Faraday's own code; nothing changes for users. | merged (#1776) |
| 3.7 | `Metrics/ClassLength` Max raised to 252 in `.rubocop_todo.yml` rather than an inline disable in `connection.rb`. | Signature comments made `Connection` longer; no code was added. | None. | merged (#1770) |

## 4. Files that stay at `typed: true` (not `strict`)

Each has a note that names the blocking error. The note is at the end of the file, not under the sigil: Tapioca copied a note placed above the first module into the user's RBI as documentation of `module Faraday` (found by the docs work, fixed and guarded by a check in #1773). The cost is that a reader does not see the reason at the top of the file.

| # | File | Why it cannot be strict without a cost |
|---|---|---|
| 4.1 | `lib/faraday/rack_builder.rb` | Seven methods forward with `...`, which cannot be signed (errors 7017/3552); see 3.1. |
| 4.2 | `lib/faraday/options.rb` | Subclass of `Struct`: strict wants the type member re-declared (5036), which would make `Faraday::Options` generic for users. |
| 4.3 | `lib/faraday/utils/headers.rb`, `utils/params_hash.rb` | Subclasses of `Hash`: same as 4.2. **Wrong, see 9.1**: fixed type members do not make the class generic for users. The files still stay at `true` for the other reasons in their notes. |
| 4.5 | `lib/faraday/middleware_registry.rb` | Strict wants `Module[untyped]` in two public signatures (5046). Tapioca exports it as `T::Module[T.untyped]`, which Sorbet understands only from 0.6.12698 (November 2025) and the `rbi` gem emits only from 0.3.8. Tested in scratch apps: with Tapioca 0.17.0 and the oldest Sorbet it allows, users silently get these two methods with no signature. I kept the bare `Module` (works everywhere) and the `true` sigil rather than typing the values `untyped`. The strict declarations are in, so the file is one sigil away. Revisit when the minimum Sorbet is 0.6.12698 or later. (#1774) |
| 4.4 | `lib/faraday/encoders/nested_params_encoder.rb` | A mixin reads instance variables of its extender (6002). I declined a rewrite with `instance_variable_get`: it is slower and changes code only for the checker. |

## 5. Process

| # | Decision | Why |
|---|---|---|
| 5.1 | One PR per file group, run in parallel: 5 annotation PRs, 5 strict PRs, gem check, docs. Each PR is reviewed by two parallel reviewers (Standards and Spec, per the code-review skill), fixed, and squash-merged into `typecheck` only with green CI. | Speed; disjoint files avoid conflicts. |
| 5.2 | Sub-agents may not edit `.ai/guidelines.md` or `CONTRIBUTING.md`; their proposed text is collected and added once by the docs PR. | These shared files conflict easily. |
| 5.3 | Small review fixes (a comment, one type) I commit myself instead of starting a sub-agent. | Cheaper and faster than a fix round. |
| 5.4 | Before merging, a branch is merged with the current `typecheck` and re-checked when newer base commits could interact with it. | A green PR can still break the base after another merge. |
| 5.5 | The docs PR (#1777) also fixes two documentation errors found by type-checking the documented examples (section 6). | They are docs, and the examples would not type-check. |

| 5.6 | The gem check in CI (#1773, merged) runs the locked Tapioca and Sorbet only, uses `path:` to the unpacked built gem instead of an installed gem (the version already exists on rubygems.org), and uses `tapioca gem` rather than `tapioca init` (which downloads community annotations from GitHub). It adds about 42 s to CI. | Hermetic and fast; a reviewer confirmed Tapioca reads the same files as for an installed gem. |

## 6. Found but not fixed (for you)

Latent bugs (runtime behaviour, so out of scope here):
- `conn.path_prefix = nil` is accepted, then the next request with a URL raises `NoMethodError`.
- `Faraday.new(url, nil)` raises `NoMethodError` (`nil.each`); `Connection.new(url, nil)` works.
- `stubs.get('/x')` without a block registers a stub that raises `NoMethodError` when it matches.
- An `Authorization` `type` with an incompatible encoding raises `NoMethodError` (`nil.zero?`).
- A test-adapter `Stub` with a plain Hash for headers fails in strict mode (`Hash#equivalent?`).

Documentation errors (fixed in #1777):
- `docs/adapters/custom/index.md` calls `connection do |conn|` without `env`.
- `docs/adapters/test-adapter.md` says `Faraday::Test::Stubs::NotFound` (it is `Faraday::Adapter::Test::Stubs::NotFound`).

YARD and the type comments:
- YARD shows every `#:` signature line as the last line of the method's description (so since the first signature PR), and a trailing `#: Type` on a constant with no doc comment becomes a docstring. #1776 gives those constants a real description; the signature lines in method descriptions remain. This is the reason for the YARD follow-up below.

Follow-ups outside Phase 1 (nothing done; for you to decide):
- The tracking issue #1759 still shows the Phase 1 boxes unticked: I did not edit the issue.
- The branches of the merged pull requests (`sorbet-*`) are still on the remote.
- Ship an `rbi/faraday.rbi` to type the `Faraday::Utils` module functions and the aliases (7.1, 7.2).
- A "minimum versions" leg for the user-side check (7.3).

- YARD does not understand the RBS comments; you suggested replacing it with a tool that does. Queued as a suggested task.

## 7. Coverage gaps found by the gem check (decided conservatively; yours to revisit)

| # | Gap | What I decided | The alternative |
|---|---|---|---|
| 7.1 | **`Faraday::Utils` module functions are untyped for users** (17 methods: `.parse_query`, `.build_query`, `.deep_merge`, `.URI`...). `Utils` uses `module_function`, and Tapioca exports the singleton copies without a signature. Inside the repo Sorbet checks them. No false errors for users, only no checking. | Documented as a known limit. No change to `lib/faraday/utils.rb` and nothing new shipped in the gem. | (a) Ship a small hand-written `rbi/faraday.rbi` in the gem (add `rbi` to `spec.files`): tested by a reviewer, Tapioca 0.20 merges it and the 17 signatures appear (545 to 562). Cost: 17 duplicated signatures and a sync check; a mismatch in a parameter list is dropped silently. (b) `extend self` instead of `module_function`: makes the instance methods public, a behaviour change. (c) `module_function :name` after the definitions: tested, makes it worse. |
| 7.2 | **Aliases and `def_delegators` are untyped for users**: `Connection#use/#request/#response/#adapter/#app/#host/#port/#scheme/#path_prefix`, `Headers#key?/#update/#store`, `ProxyOptions#host`, `NestedParamsEncoder.escape`; `RackBuilder#use/#insert` (forward with `...`). On the locked versions 545 of 620 exported methods and attributes have a signature (452 of 526 public ones). | Documented as a known limit. There is no comment-only way to sign an alias or a delegator. | The same `rbi/` file as 7.1 could type them (the parameter list must be copied exactly), or explicit `def` wrappers (a runtime change). |
| 7.3 | **Minimum versions.** With Tapioca 0.17.0 and the oldest Sorbet it allows (0.5.11088), users get about 485 of 545 signatures (483 and 487 in two measurements on different trees): the missing ones are all attribute writers (`timeout=`, `verify=`, `Env#status=`...). No false errors. Separately, old Tapioca versions (0.17.0 to 0.19.0) crash on their own with the newest Sorbet. | The docs say Tapioca 0.17 is the first version that exports the signatures and tell users to use a recent Tapioca. The CI check runs the locked versions only. A static guard fails CI if a signature would be exported as `T::Module[...]` (see 4.5). | A second "minimum versions" CI leg: feasible (about 35 s), but needs a second pinned lockfile, a `bigdecimal` workaround on Ruby 4.0, ignoring the tooling gems' RBIs and looser message matching. I judged it too fragile for now. |
| 7.4 | Should the docs state a minimum Sorbet version? | No: `T::Class[...]` works with every Sorbet that Tapioca 0.17 allows, and the docs sub-agent got the same errors on Sorbet 0.5.11090, 0.5.11222, 0.5.11504 and 0.6.13737. | |

## 8. Ecosystem check (faraday-home `scripts/ecosystem`, run on 2026-12-04)

Question: did the runtime edits of Phase 1 (section 3, the Struct conversions, the `def` writers) break any dependent gem?
Answer: **no difference found.** Every one of the 164 checks (71 smoke scripts, 93 test suites, 100 gems) gives the same result on a snapshot of `typecheck` (`9e04215`) as on a snapshot of `main` (`3c16e14`): same verdict, same number of tests run, same failing tests. About 45,000 tests of dependent gems ran against the `typecheck` snapshot.

| Verdict (vs Faraday 2.15.1) | `typecheck` | `main` |
|---|---|---|
| OK | 138 | 138 |
| PRE_EXISTING (fails the same way on 2.15.1) | 23 | 23 |
| REGRESSION | 2 | 2 |
| Could not install here | 1 | 1 |

- The two `REGRESSION` verdicts are identical on both snapshots and neither comes from the typing work:
  - `ruby-openai` 8.3.0: three `#cancel` specs. Since commit `95b33b41` on `main` (PR 1749, after the `v2.16.0.beta1` tag, where the suite still passes) Faraday no longer writes `Content-Length: 0` into `env.request_headers` for a request without a body. The adapters still send the header on the wire; only WebMock stops seeing it, and the gem's VCR matcher compares that header. A test-only fix for the gem is on the branch `fix/vcr-matcher-content-length` of your fork, and you opened the pull request upstream.
  - `ruby_llm` 2.2.3: **not a Faraday regression.** Its suite deletes recordings when specs fail, and the harness runs the snapshot side second in the same checkout. With `git checkout -- spec/fixtures && git clean -fd spec/fixtures` before each side, both sides fail the same 293 tests (same on the `v2.16.0.beta1` tag without the reset: the same two artefact failures).
- Found while checking PR 1749 against RFC 9110: with the Typhoeus adapter and ethon older than 0.19.0, a PATCH without a body now goes out with no `Content-Length` (2.15.1 sent `Content-Length: 0`). Every other adapter tested, and ethon 0.19.0 or newer, still sends exactly one.
- `datadog` and `danger` flip between runs: their suites depend on the random test order (`danger` specs call `exit`). With a fixed seed (`SPEC_OPTS="--seed N"`) they give the same result on 2.15.1, `main` and `typecheck`.
- `oauth2`: its suite cannot install in this container (a Rust build step downloads from GitHub with a client that does not trust the session proxy). Its smoke script passes on both snapshots.
- How it was run, where it differs from the README: Ruby 3.4.13 built with ruby-build (no mise here; a stand-in `mise` outside the repo points at it; `oauth2` on 4.0.10 instead of 4.0.9); test runs without the container's proxy variables; Redis and the ClickHouse stub started for the suites that need them; `libcurl4-openssl-dev` installed; the llhttp manual copy from the notes done. Afterwards, at your request, the `ruby_llm` command in `scripts/ecosystem/suites.json` was changed to restore `spec/fixtures` first (iMacTia/faraday-home#2).

## 9. Review round of 2026-12-06

You reviewed sections 2 and 7. This section records what changed, what was found while applying it, and what I recommend next. Everything was tested before it was written down; "user side" means through the RBI that Tapioca 0.20.0 makes from the built gem.

### Applied (pull requests against `typecheck`, all merged)

| # | Change | Result | Cost | Status |
|---|---|---|---|---|
| 9.1 | **(you)** Headers get `String` keys: `#: [K = String, V = untyped]` on `Utils::Headers`, and `Response#headers` returns `Utils::Headers`. `Env::MethodsWithBodies` and `Connection::METHODS` are `Set[Symbol]`, `Env::StatusesWithoutBody` is `Set[Integer]` **(you, 2026-12-07: not `Set[Integer?]`, which I had first pushed so that `Env#parse_body?` needed no edit)**, the exceptions Hash of `RaiseError` is `Hash[Integer, Class[Faraday::ClientError]]`. | User side: `each_key`, `keys`, `to_h` give Strings; a lookup by Symbol still passes; `headers.values_at(:content_type)` is reported (it returns `[nil]`). | An unfinished response returns an empty `Utils::Headers` instead of `{}` (4 objects instead of 1). `RaiseError` reads the Hash with `fetch`. `Env#parse_body?` checks the status for `nil` before `include?` (same result). `Elem` is not fixed, because Tapioca 0.20.0 writes an RBI that does not parse for a tuple with `untyped`. | merged (#1781, `eb8ccdb`, by you on 2026-12-07, approved by olleolleolle) |
| 9.2 | **(you)** `Faraday::Utils` uses `extend self`; the delegators and aliases are methods with a signature (`Connection`, `ProxyOptions`, `Env#params_encoder`, `Response#[]`, the encoders, `Headers`, `ParamsHash`, `Options`). | User side: 583 signatures, up from 545. 20 public methods are left without one (9.5). | An includer of `Faraday::Utils` gets public helpers. `conn.use`, `request`, `response`, `adapter` allocate one or two more objects per call while a connection is built (127 to 133 in the benchmark case with a middleware block; you can avoid it by keeping `...` and signing them in the `rbi/` file). Aliases cost one more call (about 20 ns). | #1782, merged (`b9abe73`) |

### Found while applying

| # | Finding |
|---|---|
| 9.3 | Tapioca exports a constant as its bare class (`T.let(T.unsafe(nil), Set)`), whatever the source says, and the `rbi/` file cannot change it. So the constant types of 2.9 and 2.12 only check Faraday's own code. What I said about users being affected by them was wrong. |
| 9.4 | Tapioca 0.20.0 writes `fixed: [String, #<T::Types::Untyped:0x...>]` for a type member fixed to a tuple that holds `untyped`. Worth reporting upstream. |
| 9.5 | The 20 public methods still without a signature: 8 `RackBuilder` methods that forward with `...`; `fetch`, `delete_if`, `keep_if`, `select!`, `filter!`, `reject!` of `Headers` and `fetch` of `ParamsHash`; the 5 logger methods of `Logging::Formatter`. |

### Recommendations (**you, 2026-12-07: build all four, in one PR** — see 9.14 to 9.20)

| # | Recommendation | Evidence | Cost |
|---|---|---|---|
| 9.6 | **Interfaces as plain runtime modules, on return types only**: `Faraday::App` (`call`) and `Faraday::ParamsEncoder` (`encode`, `decode`), included by `Middleware` and `Adapter` and extended by the two encoders; used by `Middleware#app`, `RackBuilder#app`, `#to_app`, `Handler#build`, `RequestOptions#params_encoder`, `Utils.default_params_encoder`. Parameters and writers stay `untyped`. No `@interface`, no abstract methods. | Prototype: `srb tc` clean, specs and allocations unchanged, 548 signatures. With an untyped third-party gem nothing changes for its users: every scenario passes as before. With `@interface` and typed parameters instead, a lambda or a duck-typed object as app, encoder or instrumenter is error 7002, and every signed `call` in a subclass is error 5051. | `app.close` or `app.options` on the reader becomes error 7003 for users. An includer without `call` answers `respond_to?(:call)` with true. The `params_encoder=` writer becomes a `def`. |
| 9.7 | **State Tapioca 0.20 as the minimum.** | 0.20.0 (2026-09-15) requires Sorbet 0.6.12698, rbi 0.4.1 and Ruby 3.3. That is exactly the Sorbet that understands `T::Module[...]`. Tested with those oldest versions: `Module[untyped]` works, the writer signatures are there. | Closes 4.5 (`middleware_registry.rb` can be strict) and 7.3. One false error on Sorbet 0.6.12698 (`proxy&.update(uri: ...)` in a valid sample), gone on 0.6.13737. |
| 9.8 | **Ship `rbi/faraday.rbi`** for the 15 methods of 9.5 that cannot have a comment signature, with a sync check in the user-side harness. | Prototype: Tapioca merges the file; wrong calls are reported. It needs rbi 0.4.1 (so 9.7) for the `...` methods. | The file must have no sigil and no comments, and `::`-qualified names. Tapioca drops an entry without a word when the code has a comment signature or the parameters differ, hence the sync check. |
| 9.9 | **`Utils::ParamsHash` gets `String` keys** like `Headers`. | `srb tc` clean with `#: [K = String, V = untyped]`. | None found. |
| 9.10 | Not recommended: rewriting the `RackBuilder` methods with `*args, **kwargs, &block` (6 more objects for every `Faraday.new`, and a spec pins `response(...)`); overloads for `Connection#options` through the RBI (`connection.rb` would go back to `typed: true`); a union for `Error#response` or a Hash for `Middleware#options` (documented code would fail). | Tested. | |

### Review round of 2026-12-07

Your three points on [#1782](https://github.com/lostisland/faraday/pull/1782), then the four recommendations, built in [#1784](https://github.com/lostisland/faraday/pull/1784).

**(you, 2026-12-07: "Merge both please")** Both are merged into `typecheck`, squashed: #1782 as `b9abe73`, then #1784 as `097a74e` after `typecheck` was merged into its branch and CI was green on the result (20 jobs).

| # | Decision | Why | Cost / open question |
|---|---|---|---|
| 9.11 | **(you)** `ProxyOptions#scheme`, `#host`, `#port`, `#path` return `nil` when there is no uri (`uri&.host`). The `uri` accessor stays nilable. Pushed to #1782 (`e2cd952`). | You asked for one of two: nilable results, or no `nil` uri at all. A `ProxyOptions` without a uri is a state Faraday itself builds (`ProxyOptions.from('')`, `from(user: 'u')`, `Faraday.new(proxy: '')`), and `#user` and `#password` already return `nil` there. So the first. | **Behaviour change**: these readers raised `NoMethodError` (with a Forwardable warning). A spec from #1733 pinned the error and now expects `nil`. The four writers still raise without a uri: a silent no-op on a write would hide a bug. **(you, 2026-12-08: agreed, the writers keep raising.)** |
| 9.12 | `Connection#url_prefix` is not nilable, and nothing changed in the code. Only the docs of `#scheme`, `#host`, `#port` say when they are `nil`. | The reader always returns a URI. The nilable results come from the URI: `Faraday.new.host` is `nil`, `Faraday.new('/relative').scheme` is `nil`. | None. |
| 9.13 | `Connection#builder` is typed (`RackBuilder`). Only a local in `use`, `request`, `response` and `adapter` is `untyped`. | Sorbet rejects a splat after another argument (`stack.use(klass, *args, ...)`, error 7019), whatever the callee's signature. The other forms lose more: a lone splat loses the typed first parameter, `...` cannot have a comment signature, anonymous `*`/`**` needs Ruby 3.2. | Sorbet does not check those four internal calls; the specs do. |
| 9.14 | The interfaces are two files, `lib/faraday/app.rb` and `lib/faraday/params_encoder.rb`, plain modules whose methods are `def call(env) = super`. No `include Kernel`. | One constant per file. Tapioca drops `include Kernel` from a module anyway. | Two new constants in `Faraday`; none of the 100 ecosystem gems uses either name. |
| 9.15 | The return types are `App & Object` and `(ParamsEncoder & Object)?`, not the bare module. | Sorbet gives a module type no `Kernel` methods: `app.respond_to?(:close)` and `encoder.nil?` would be errors. | Users read `T.all(::Faraday::App, ::Object)` in the RBI. |
| 9.16 | `Connection#app` and `Env#params_encoder` are typed too (9.6 did not list them). `Env#params_encoder` is nilable, like the member it reads. | They return the same objects. | Stricter for users: `env.params_encoder.decode(q)` without a nil check is reported (it is `nil` until someone sets one). Three internal call sites changed: the test adapter and `RaiseError` use the value of `params_encoder \|\|= default`, and `Stubs#params_match?` casts. |
| 9.17 | `rbi/faraday.rbi` signs **19** methods, not 15: the 5 logger methods of `Logging::Formatter` are in, all `untyped`. | With them, the check can be absolute: **no public method without a signature**, with no list of exceptions to keep. | The 5 signatures say nothing. `use_symbol` is private and stays unsigned. |
| 9.18 | The sync check (`typecheck/user_check/check_fallback_rbi.rb`) loads the built gem and compares: the method exists, has no comment signature in `lib/`, and its hand-written signature is in the merged RBI. | The fork's prototype compared two Tapioca runs; this needs one, and it also catches a method that was removed from the gem. Each failure message was seen by breaking the file on purpose. | It reads `Method#source_location` and the comment lines above it. |
| 9.19 | `Connection#use` takes `Module[untyped]` or a Symbol. `Connection#adapter` takes `Module[untyped]`, a String or a Symbol. | `conn.use 'Klass'` raises `ArgumentError` (the String is compared with `Faraday::Adapter`), so the String in #1782's signature was wrong. A module with `new` works at runtime, and `Class[untyped]` rejected it. `Module[untyped]` is possible now that Tapioca 0.20 is the minimum. | Stricter for a String, wider for a module. |
| 9.20 | Tapioca 0.20 is also written in `typecheck/Gemfile` (`>= 0.20`). The false error of 9.7 is bisected: Sorbet 0.6.12698 to 0.6.12732 report it, 0.6.12743 does not. It is in the known limits. | So that the lockfile cannot go below the documented minimum. | None. |
| 9.21 | A valid sample is run once with Ruby before it is committed (added to the guidelines). | The valid samples are only type-checked. Two of mine described code that fails: `stack.use :instrumentation` (not registered on `Faraday::Middleware`), and a `sig { params(app: Faraday::App) }` that `sorbet-runtime` rejects when the next app is a duck type. The second became a warning in the docs. | None. |

Result on `typecheck` (`097a74e`), on the user side: 605 signatures (583 after #1782), 13 valid samples, 74 expected errors, allocations unchanged, 1203 unit examples.


## 10. `typecheck` as the 2.17 candidate (run on 2026-12-08)

Question: is `typecheck` (`097a74e`, with #1781, #1782 and #1784) safe to release as 2.17 for the top 100 dependent gems?
Answer: **nothing found that comes from the typing work.** One known difference from 2.15.1 remains, and it comes from `main` (PR 1749).

Snapshot of `origin/typecheck` `097a74e` with the version set to 2.17.0, compared with Faraday 2.15.1 (the latest release), same harness and container set-up as section 8.

| Verdict (vs 2.15.1) | Checks |
|---|---|
| OK | 138 |
| PRE_EXISTING (same failing tests on 2.15.1) | 23 |
| REGRESSION | 1 (`ruby-openai`) |
| FIXED_ON_BETA | 1 (`danger`, random order, see below) |
| Could not install here | 1 (`oauth2` suite) |

- 164 checks: 71 smoke scripts (603 checks, 70 OK, `inspec-core` fails the same on 2.15.1) and 93 test suites, about 45,000 tests on each side.
- Every `PRE_EXISTING` check fails the same tests on both sides (no test fails only on the candidate, same number of tests run).
- `ruby-openai` 8.3.0: the same three `#cancel` specs as in section 8 (`batches_spec.rb:97`, `runs_spec.rb:132`, `vector_store_file_batches_spec.rb:87`). Cause: PR 1749 on `main`, not the typing work. It only affects what WebMock sees, and the fix is in the gem's tests. **This ships with 2.17**, with the Typhoeus/ethon note of section 8.
- Three results differ from the `typecheck` run of section 8. None comes from Faraday:
  - `diplomat`: 90 failures on **both** sides. WebMock 4.4.0 was released between the runs and rejects `to_return(OpenStruct.new(...))`, which the gem's specs use. With WebMock locked to 4.1.0 (the version of the earlier run): 281 examples, 0 failures on 2.15.1 and on the candidate.
  - `danger` (`FIXED_ON_BETA`) and `datadog` (OK on both sides now): random test order, as in section 8. With the same seed both sides give the same result (`danger` seed 22472: 1271 examples, the same 4 failures; seed 10388: both stop at 1029 examples; `datadog`: 240 examples, 0 failures with two seeds).
  - `ruby_llm`: `PRE_EXISTING` now (293 failures on both sides), because the harness restores the recordings first.
- `oauth2`: same install failure as section 8; its smoke script passes.
- `main` is 3 commits ahead of the merge base (`97a8926`: workflow versions and the WebMock requirement in the `Gemfile`). None touches `lib/`, so the merge of `typecheck` into `main` has the code that was tested.

### Sorbet in the dependent gems

- Of the 100 gems, only **dependabot-core** runs Sorbet in CI and has a Tapioca RBI for Faraday. `datadog`, `httpx`, `oauth2` and `faraday-logging-color_formatter` have RBS files checked with Steep; they do not read Faraday's signatures. No dependent gem ships RBI files.
- dependabot-core `v0.405.0` (its own lockfile: Sorbet 0.6.13449, Tapioca 0.19.2; Ruby 4.0.10 here instead of 4.0.5), its two CI steps `tapioca gem --verify` and `srb tc`:

| Faraday | Tapioca | `tapioca gem` | `srb tc` | Faraday methods with a signature |
|---|---|---|---|---|
| 2.14.3 (their lockfile) | 0.19.2 | up to date | No errors | 0 |
| 2.17.0 candidate (the built gem) | 0.19.2 | regenerates `faraday@2.17.0.rbi`, no errors | No errors | 548 |
| 2.17.0 candidate (the built gem) | 0.20.0 (their `~> 0.19` allows it) | regenerates, no errors | No errors | 605 |

- A probe file in their tree shows the signatures are live: `conn.get('/x')` is a `Faraday::Response`, `response.status` is `T.nilable(Integer)`, and `conn.get(1)` is reported (7002). Their rbi-central annotation file for Faraday (`sorbet/rbi/annotations/faraday.rbi`) does not conflict.
- New fact: Tapioca 0.19.2 (below the documented minimum of 0.20) gives the attribute **writers** no signature (`attr_accessor` with a comment signature: reader signed, writer not). Less is checked, nothing is wrong. `rbi/faraday.rbi` and `T::Module[...]` are accepted by their Sorbet.
