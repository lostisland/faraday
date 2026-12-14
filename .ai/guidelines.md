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
- `bundle exec rake bench:allocations` fails when a case allocates 10 or more objects per call above `bench/allocations.yml` (`MAX_INCREASE` in `bench/allocations.rb`). CI runs it on the Ruby version recorded in that file. A few extra allocations are fine when they keep the code simple: do not make code harder to read to save them. When a larger increase is intended, run `bundle exec rake bench:allocations:update` and commit the new baseline, so the review shows the cost.
- Building a connection with a URL reads the proxy environment variables, so the counts are only comparable with them unset. In a sandbox that sets them (such as Claude Code cloud sessions), run `env -u HTTP_PROXY -u HTTPS_PROXY -u http_proxy -u https_proxy -u NO_PROXY -u no_proxy bundle exec rake bench:allocations`.
- `bundle exec rake 'bench:compare[ref]'` times this checkout against a git ref in alternate rounds. Timings are noisy, so it only warns (the Benchmark workflow runs it on pull requests). Never assert on timings in specs.

## Type Checking
- Faraday is type-checked with Sorbet and has no runtime dependency on it: signatures are RBS comments (`#:`) in `lib/`, never `sig {}`, `T::Sig`, `T.let`, `T.cast`, `T.must` or `sorbet-runtime`. The syntax is in <https://sorbet.org/docs/rbs-support>. Users read the signatures through Tapioca (0.20 or later), see `docs/advanced/type-checking.md`.
- A method that cannot have a `#:` comment gets a `sig` in `rbi/faraday.rbi`, a hand-written file that the gem ships and Tapioca merges into the RBI it makes for users. It is a fallback, for these cases only: a method that forwards with `...` (`RackBuilder#use`, `Headers#fetch`), one whose `super` Sorbet cannot follow (`Headers#delete_if`), and one made by `alias` or `def_delegators` that cannot become a `def` (`RackBuilder#insert_before`, the logger methods of `Logging::Formatter`). Sorbet does not check that file against `lib/`, so a comment signature always comes first. In it: no comments (Tapioca copies them to users) and no sigil; every constant starts with `::`; the parameter list is the one Tapioca generates for the method (`...` becomes `*args, **kwargs, &block`, same count and kinds), or Tapioca drops the signature without a word; overloads (two `sig`s) are allowed there. `typecheck/user_check/check_fallback_rbi.rb` (run by `typecheck/user_check/run`) fails when a method of the file is not in the gem, has a comment signature in `lib/`, or lost its signature in the merge, and when any public method has no signature.
- Run `srb tc`, `tapioca gem --verify` and `tapioca check-shims` with `BUNDLE_GEMFILE=typecheck/Gemfile` (see the "Type Checking" section of `.github/CONTRIBUTING.md`). `typecheck/Gemfile` lists the runtime dependencies of `faraday.gemspec`: keep them in sync.
- Every file in `lib/` starts with `# typed: true` (or `strict`), then `# frozen_string_literal: true`. Tapioca reads the comments only of files that have a sigil: without one, the file exports no signatures.
- Check a signature against documented usage with `ruby typecheck/user_check/run` (CI job "typecheck as a user"): it builds the gem and type-checks the samples of `typecheck/user_check/` against the RBI that Tapioca makes from it, as a user's project would. A signature change that users will see needs a sample there: `valid/` for documented usage (no error allowed; if it fails, the signature is too strict: fix it, never weaken the sample), `invalid/` for the mistake the signature catches (each wrong line ends with `# error: <code>`). For a quick experiment, run it with `--keep` and put a scratch file in the app it prints. A new kind of `#:` comment that the export could lose also gets a line in `typecheck/user_check/check_rbi.rb`. The valid samples are only type-checked, so run a new one once with Ruby to see that it describes code that works.

### Form of a signature
- A signature is a `#:` comment on the line directly above the `def`, below the YARD comment; a long one continues with `#|`. Name the positional parameters as in the code, and the block parameters too when the block has a `@yieldparam` (the docs take the names from there). The signature is the only place for a type: the YARD tags give the descriptions, see "Documentation" below. A method that uses `yield` or `block_given?` needs an explicit `&block` parameter to declare the block type; keep the `yield`, because `block.call` allocates a `Proc`.
- Above an `attr_reader`, `attr_writer` or `attr_accessor` the comment is a bare type (`#: String`), not a method signature (error 3550). One `attr_*` per signature when the types differ.
- Abstract methods: `# @abstract` alone on its line (text after it disables it) on the module and on each method, a `#:` signature, and the body `= super` (see `OptionsLike`). Implementations carry `# @override`. RuboCop's `Lint/UselessMethodDefinition` is excluded for `lib/faraday/options_like.rb`. `# @requires_ancestor:` must be true for every includer, so require only third parties (`Kernel`, `Module`); it cannot require methods the extender provides: call them with `__send__(:name, ...)`.
- Do not use type aliases, new generic classes (`#: [T]`), `@final`, `@sealed`, `@interface` or literal types (`FalseClass` and `TrueClass`, not `false` and `true`): they restrict users who subclass Faraday classes, or may not survive the export. A subclass of a generic core class may fix the type members of its parent (`#: [K = String, V = untyped]` above `class Headers < ::Hash`): it is not generic for users, who still write `Faraday::Utils::Headers`, and it gets a line in `TYPE_MEMBERS` of `typecheck/user_check/check_rbi.rb`. Do not fix a type member to a tuple that holds `untyped` (`Elem = [String, untyped]`): Tapioca 0.20.0 writes an RBI that does not parse. `Module[untyped]` is fine, and `typed: strict` requires it instead of a bare `Module` (error 5046): Tapioca exports it as `T::Module[T.untyped]`, which needs the Sorbet that Tapioca 0.20 requires (0.6.12698), the minimum for users.
- Define the methods users call with an explicit `def` (the HTTP verbs of `Connection`): Sorbet and Tapioca do not see methods made by a `class_eval` string or a `define_method` loop, and Tapioca exports an `alias` and a `def_delegator` without a signature. For another name of a method, write `def key?(key) = include?(key)` with its own signature; for a delegator, write the method out (`def host = url_prefix.host`). Call `self.[]=(key, value)`, not `self[key] = value`, when the return value of `[]=` matters (`Headers#store`). A module of helpers uses `extend self`, not `module_function`, whose singleton copies are exported without a signature (`Faraday::Utils`). In `case`/`when` use `URI::Generic`, not the `URI` module. A method is `void` only when no caller uses the return value; a constructor that subclasses inherit (`self.from`) returns `instance`.

### Choosing types
- A signature is a promise to users: a type that is too strict makes their type check fail on code that works. Describe what the code accepts and returns, from the code, the specs and the docs; when in doubt be wider (a union, or `untyped`) for parameters and writers. Prefer a type that needs no cast and no change to the code over a precise one that does.
- Nil in readers: not nilable when Faraday sets the value before user code sees it in a request made through a `Connection` (`Env#url`, `Env#method`, `Request#headers`), even though an object built by hand can hold `nil`. Nilable on the response side (`Env#status`, `Env#response_headers`, `Response#status`) and for the members of the options classes.
- Duck types are `untyped` wherever Faraday accepts them (an app that needs `#call`, a logger, an instrumenter, a `params_encoder`, an input that only needs `#to_hash`): the dialect has no structural types, and a nominal type on a parameter rejects the lambdas and the objects of untyped gems that work today.
- `Faraday::App` (`call`) and `Faraday::ParamsEncoder` (`encode`, `decode`) are the two interfaces, used on return types only: `Middleware#app`, `Connection#app`, `RackBuilder#app` and `#to_app`, `Handler#build`, `RequestOptions#params_encoder`, `Env#params_encoder`, `Utils.default_params_encoder`. They are plain runtime modules whose methods are `def call(env) = super` with a signature: no `@interface`, no `@abstract` (implementing an abstract method needs `override`, and then every signed `call` in a subclass of `Middleware` is error 5051). `Middleware` and `Adapter` include `App`; the two encoders extend `ParamsEncoder`. Write the return type `App & Object` (`(ParamsEncoder & Object)?`): Sorbet gives a bare module type no `Kernel` methods, so `app.respond_to?(:close)` and `encoder.nil?` would be errors. Never name them in a parameter or a writer: the writer of such a member is a `def` that takes `untyped` (see "`typed: strict`"). Inside Faraday, call a method that is not in the interface through an untyped local (`Connection#close`). Do not add an interface for the instrumenter or the logger: they are third-party objects.
- A method with two shapes is `untyped`, because `.rb` files have no overloads (`Connection#options`). `Utils::Headers` fixes the key type of `Hash` to `String` and signs the lookups it overrides (`[]`, `[]=`, `key?`, `delete`, `dig`) with `Object` keys: users get String keys from `each_key`, `keys` and `to_h`, and `headers[:content_type]` still type-checks. A method that returns headers returns `Utils::Headers`, not `Hash`, or the Symbol lookup is an error. `Utils::ParamsHash` is typed the same way: it turns every key into a String, so all its lookups take `Object`.
- A block signature has a fixed arity: a stored Proc passed with `&` must match it, a literal block may take fewer parameters. A block that takes a block is `{ (?) -> untyped }`; a block that Faraday only passes on to `new` is `?{ (untyped) -> untyped }`.
- A constant gets the type of what it holds (`Set[Symbol]`, `Set[Integer]`, `Hash[Integer, Class[Faraday::ClientError]]`), and the code that reads it adapts without a cast: `fetch` instead of `[]` where the key is known to be there, a local and a `nil?` check before `include?` with a nilable reader (`Env#parse_body?`). Do not widen the element type to make a call pass (`Set[Integer?]` for a Set that never holds `nil`). These types only check Faraday's own code: Tapioca exports a constant as its bare class (`Set`, `Hash`).
- Do not write `Faraday::Options.new(...) do ... end`: Sorbet makes the methods of the block private methods of `Struct` (error 7031). A plain `Struct.new` block is seen, but new classes do not use `Struct` anyway, see "Options Classes". Write a normal class with `attr_accessor`s, like `Request`.

### `typed: strict`
- Declare an instance variable by annotating the assignment that already exists (`@x = x #: Type`, `@memo ||= v #: Type?`; a class-level cache on its `||=` line). Never add an assignment only to declare one: it changes `instance_variables`, `inspect`, `Marshal.dump` and object shapes.
- A constant needs a type unless its value is a plain literal (`COERCIONS = {...}.freeze #: Hash[Symbol, untyped]`). A bare `Hash`, `Array` or `Class` needs type arguments (error 5046). A trailing `#: Type` on a constant that has no doc comment is all YARD sees of it, and the docs don't show the type of a constant: give the constant a one-line doc comment.
- A file cannot declare an instance variable of its parent class (error 6002): if the parent leaves one undeclared, raise the parent to `strict` first. Do not read it through the public reader instead, a subclass may override it.
- Sorbet gives the instance variable of an `attr_reader` and an `attr_writer` one type. When a writer must accept more than the reader returns, or a non-nilable reader has no assignment in `initialize`, keep the typed `attr_reader`, write the writer with `def x=(value)` and declare the variable `untyped` in it, with `# rubocop:disable Style/TrivialAccessors` and a reason.
- Five files stay at `typed: true`: `options.rb` (a `Struct` subclass): strict mode asks it to re-declare the type members (error 5036); `utils/headers.rb` and `utils/params_hash.rb`: they fix `K` and `V`, but strict mode wants `Elem` too (see above), and some of their methods cannot have a comment signature; `rack_builder.rb`: methods that forward with `...` cannot have a comment signature (5003, 7017), and a signature in `rbi/faraday.rbi` does not count for strict mode; `encoders/nested_params_encoder.rb`: mixins read instance variables of their extender (6002). Say why in a short note at the end of the file, never above the first class: Tapioca copies the comments above a class into the user's RBI, even after a blank line.

### Casts and edits
- Do not change behaviour to please Sorbet, and do not hoist or reorder reads: a local per use (`x = obj.reader`) keeps the evaluation order and count. Small edits that keep the behaviour are fine, if the specs and `bundle exec rake bench:allocations` stay the same.
- Prefer fixing the signature over a cast. A cast must be needed (remove it and run `srb tc`) and carries a one-line comment that says why Sorbet cannot follow. The forms are `expr #: as Type`, `#: as !nil` and `#: as untyped`. A hook that only subclasses define (called after `respond_to?`) is called through an untyped local with `__send__` (never `send`, a subclass can define its own), not through an abstract method.
- A trailing `#:` comment runs to the end of the line: it cannot cast the middle of an expression, and a modifier `if` swallows it. Cast on its own local, or after `end` for a multi-line expression. RuboCop rejects `x = x #: untyped` (`Lint/SelfAssignment`): use a new local named for what the value is.

### Sorbet facts that cost time
- Dynamic constant references (`self.class::X`, `self::X`) are rejected: read the members of an options class through `self.class.member_names`, and another constant that subclasses may override with `const_get(:X)` behind a private method.
- A method that takes `...` cannot have a comment signature (error 5003), and rewriting it with `*args, **kwargs, &block` allocates more: when it runs on each request it keeps `...`, with a comment, and gets its signature in `rbi/faraday.rbi` (`Headers#fetch`). A method that only runs when a connection is built may take `*args, **kwargs, &block` and a signature (`Connection#use`): commit the new allocation baseline. To forward `...` after another argument, use `untyped_self.__send__(:name, x, ...)`. A splat of a typed array of unknown size, or after other positional arguments (`m(a, *rest)`), is rejected (error 7019): only a lone `m(*untyped)` and a bare `super` pass.
- An explicit `&block` passed to an overloaded core method (`super(x, &block)` in a `Hash` subclass) gives error 7002: forward the block implicitly and name the parameter `&_block`.

### SemVer
- SemVer covers the runtime behaviour of the code, not its signatures. A signature may become more accurate, and so stricter, in a minor or patch release when it only describes what the code already does: say so in the pull request description, so that the release notes list it. A signature change that comes with a behaviour change follows the normal rules. The policy for users is `docs/advanced/type-checking.md` ("SemVer and signatures").

### Generated files
- `sorbet/rbi/gems/` is generated by `tapioca gem`: never edit it. Declare constants of optional gems in `sorbet/rbi/shims/`.

## Documentation
- All new public APIs must be documented with YARD-style comments: a description, and tags for what the reader needs to know (`@param`, `@return`, `@yield`, `@yieldparam`, `@example`, `@raise`, `@see`...).
- A type is written once, in the signature. Tags give descriptions only: `@param url the base URL`, not `@param url [String, nil] the base URL`. The docs give every parameter, block and return value of the signature its type, and list the ones without a tag too, so leave out a tag that would have no description. The exception is a value the signature accepts as any object (`untyped`, `Object`): there a tag keeps a YARD type that says more, such as a duck type (`@param params [Hash, #to_hash]`). Methods without a comment signature (those of `rbi/faraday.rbi`, and the ones that take `...`) keep their YARD types.
- YARD reads a bracket right after the first word of a tag's description as a type list: `@return certificate (Excon only)` is an invalid tag, which CI reports. Rephrase it (`@return the certificate, for Excon only`).
- The API docs (rubydoc.info) are built with YARD, which doesn't read RBS comments. `.yardopts` loads `yard/rbs_comments.rb`. It moves the `#:`/`#|` lines out of the description into an `@rbs_signature` tag (rendered as "Signature" by `yard/templates/default/tags`), drops `@requires_ancestor:`, and gives the tags the types of the signature (`yard/rbs_comments/type_tags.rb`, with the `rbs` gem, converted to YARD's notation by `yard/rbs_comments/yard_types.rb`: `String?` is `String, nil`, and `self` or `instance` is the class). Never write an `@rbs_signature` tag by hand. A new kind of Sorbet-only comment line that would show up in the docs gets a pattern in `yard/rbs_comments.rb`.
- CI (job "linting") runs `bundle exec yard-junk --path lib`, `bundle exec yard doc --fail-on-warning` and `bundle exec ruby yard/check.rb` (no signature in a description, a "Signature" section on every object with one, no tag that repeats a type of the signature). `bundle exec ruby yard/remove_repeated_types.rb` removes the repeated types, and checks that the docs stay the same. A link to a method that a class gets from `extend` may not resolve: link to where it is defined, e.g. `{Faraday::MiddlewareRegistry#register_middleware Faraday::Request.register_middleware}`.
- `yard/` is a development tool: it is not in the gem (`spec.files`), and Sorbet doesn't check it.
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

## Specs (OpenSpec)

`openspec/specs/` holds high-level specs of Faraday's **public interface**, one folder per capability (`connection`, `middleware`, `errors`, `adapters`, `params-encoding`). They must always describe what the code on `main` does. Each spec's `<!-- covers: -->` line names the classes it owns.

- **OpenSpec is optional for contributors.** A plain PR without a change proposal is welcome. The OpenSpec skills are committed in `.agents/skills/` (linked from `.claude/skills/`), so agents can use them, but nobody has to install the OpenSpec CLI.
- **Changing public API or user-visible behaviour?** Edit the owning `openspec/specs/<capability>/spec.md` in the same PR. Then run the `openspec-validate` skill to check that the code and the specs agree, and, if you have Node, `npx @fission-ai/openspec validate --all --strict` (CI runs it when `openspec/` changes).
- **Internal refactor, performance, tests, docs?** No spec change is needed. Don't touch `openspec/`.
- The change workflow (`openspec-propose`, `openspec/changes/`) is optional. If you use it, sync the deltas into `openspec/specs/` before the PR is merged.
- Mark internal methods that must stay `public` in Ruby with `# @api private`, so they are not treated as public interface.
- `openspec-validate` is a Faraday skill, not one OpenSpec generates: `openspec update` leaves it alone. Regenerate the others with `openspec update` (project scope is set in `openspec/config.yaml`).

---

*Keep this file current and aligned with the real conventions and architecture of the Faraday codebase.*