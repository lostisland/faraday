## Contributing

In Faraday we always welcome new ideas and features, however we also have to ensure
that the overall code quality stays on reasonable levels.
For this reason, before adding any contribution to Faraday, we highly recommend reading this
quick guide to ensure your PR can be reviewed and approved as quickly as possible.

We are past our 1.0 release, and follow [Semantic Versioning][semver]. If your
patch includes changes that break compatibility, note that in the Pull Request, so we can add it to
the [Changelog][].


### Policy on inclusive language

You have read our [Code of Conduct][], which includes a note about **inclusive language**. This section tries to make that actionable.

Faraday has a large and diverse userbase. To make Faraday a pleasant and effective experience for everyone, we use inclusive language.

These resources can help:

- Google's tutorial [Writing inclusive documentation](https://developers.google.com/style/inclusive-documentation) teaches by example, how to reword non-inclusive things.
- Linux kernel mailing list's [Coding Style: Inclusive Terminology](https://lkml.org/lkml/2020/7/4/229) said "Add no new instances of non-inclusive words, here is a list of words not include new ones of."
- Linguistic Society of America published [Guidelines for Inclusive Language](https://www.linguisticsociety.org/resource/guidelines-inclusive-language) which concluded: "We encourage all linguists to consider the possible reactions of their potential audience to their writing and, in so doing, to choose expository practices and content that is positive, inclusive, and respectful."

This project attempts to improve in these areas. Join us in doing that important work.

If you want to privately raise any breach to this policy with the Faraday team, feel free to reach out to [@iMacTia](https://ruby.social/@iMacTia) and [@olleolleolle](https://ruby.social/@olleolleolle) on the Mastodon instance ruby.social.


### Required Checks

Before pushing your code and opening a PR, we recommend you run the following checks to avoid
our GitHub Actions Workflow to block your contribution.

```bash
# Run unit tests and check code coverage
# (this excludes the integration tests, which need service containers)
$ bundle exec rake

# Check code style
$ bundle exec rubocop

# Check the API docs (see "API Documentation" below)
$ bundle exec yard-junk --path lib
$ bundle exec yard doc --fail-on-warning
$ bundle exec ruby yard/check.rb
```


### Performance Checks

The [CI workflow](workflows/ci.yml) counts the objects that each hot path in `bench/cases.rb` allocates
per call. It fails if a count is 10 or more above the baseline in `bench/allocations.yml`. A few extra
allocations are fine when they keep the code simple:

```bash
# Check the allocation counts (on the Ruby version recorded in bench/allocations.yml)
$ bundle exec rake bench:allocations

# After an intended increase (or a decrease), record the new counts and commit the file
$ bundle exec rake bench:allocations:update

# Compare the speed of your checkout with main, or with any git ref
$ bundle exec rake 'bench:compare[origin/main]'
```

The [Benchmark workflow](workflows/benchmark.yml) runs `bench:compare` on pull requests that change `lib/`,
and shows the result in the job summary. Timings on shared runners are noisy, so it only warns.


### Type Checking

Faraday is type-checked with [Sorbet](https://sorbet.org). Type signatures are
[RBS comments](https://sorbet.org/docs/rbs-support) in `lib/`, like `#: (String) -> Integer` above a method,
so Faraday has no runtime dependency on Sorbet. Users get the signatures through Tapioca (0.20 or later),
see [Type Checking][typechecking] on the website.

Sorbet is in the main Gemfile, so `bundle exec srb tc` works after a plain `bundle install`, and so does
the Sorbet extension of your editor (it runs `bundle exec srb tc --lsp`, and needs Ruby 3.3 or later for Tapioca
to be in the bundle). Your Sorbet may be newer than the one CI uses.

Tapioca needs Ruby 3.3 or later, so the full set of tools has its own Gemfile, `typecheck/Gemfile`, whose lockfile
pins the versions CI uses. The [CI workflow](workflows/ci.yml) runs these checks on Ruby 4.0:

```bash
# Install the tools
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle install

# Type-check lib/
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec srb tc

# Check that sorbet/config ignores every folder but lib/ and sorbet/rbi/ (new folders need an --ignore)
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec ruby typecheck/check_inputs.rb

# After a change to the runtime dependencies (in faraday.gemspec, and in typecheck/Gemfile too),
# regenerate their RBIs in sorbet/rbi/gems/
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec tapioca gem

# Check that the RBIs are up to date, and that the shims don't duplicate them
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec tapioca gem --verify
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec tapioca check-shims
```

The name of each RBI includes the version of its gem (e.g. `json@3.2.0.rbi`). So when Dependabot updates
`typecheck/Gemfile.lock`, CI fails until someone runs `tapioca gem` on the Dependabot branch and commits the new RBIs.
Constants that Sorbet cannot find because they come from optional gems (e.g. `ActiveSupport::Notifications`)
are declared in `sorbet/rbi/shims/`.

#### Writing signatures

A signature is a `#:` comment on the line above the `def`, below its YARD comment. A long one continues with `#|`:

```ruby
# @yield for further request customizations
#: (
#|   ?(String | URI::Generic)? url,
#|   ?Hash[String | Symbol, untyped]? params,
#|   ?Hash[String | Symbol, untyped]? headers
#| ) ?{ (Request) -> void } -> Response
def get(url = nil, params = nil, headers = nil, &block)
```

Every file in `lib/` starts with a `# typed:` sigil, and signatures are comments, never `sig {}` or `T.let`.
A signature is a promise to the users of Faraday: describe what the code accepts and returns, and be wider when in doubt.
The rules for choosing types, for `typed: strict` and for casts are in [`.ai/guidelines.md`](../.ai/guidelines.md),
under "Type Checking". Read them before you write a signature.

A method that cannot have a comment signature gets a `sig` in [`rbi/faraday.rbi`](../rbi/faraday.rbi) instead.
That is a method that forwards its arguments with `...`, one that calls `super` in a way Sorbet cannot follow, and one
made by `alias` or `def_delegators`. The file is part of the gem, and Tapioca merges it into the RBI it makes for users.
It is a fallback: Sorbet does not check it against the code, so prefer a comment signature whenever one is possible.
Write the parameters as Tapioca exports them (`def use(klass, *args, **kwargs, &block); end` for `def use(klass, ...)`),
start every constant with `::`, and write no comments in it: Tapioca copies them to users.
`typecheck/user_check/run` fails when a signature of that file does not reach users, and when a public method has
no signature at all.

The API docs show the signature in a "Signature" section of the method, and give its types to the YARD tags,
which therefore have none of their own, see [API Documentation](#api-documentation).

A pull request that makes a signature stricter, even though the code already behaved that way, should say so in its
description, so that it can be listed in the release notes. Faraday follows SemVer for what the code does at runtime,
not for its signatures (see [SemVer and signatures][semver-signatures] on the website).

#### Checking the gem as a user would

`srb tc` checks `lib/` against itself, with our own `sorbet/config`. Users get something else: they install
the gem, and Tapioca turns its RBS comments into `sorbet/rbi/gems/faraday@x.y.z.rbi`.
`typecheck/user_check/run` checks that part too, in a temporary directory (about 20 seconds, it needs Ruby 3.3 or
later and network access to rubygems.org and github.com, but not the `typecheck/Gemfile` bundle):

```bash
$ ruby typecheck/user_check/run
```

1. It builds the gem (`gem build faraday.gemspec`), unpacks it and makes a new app that depends on those files, with
   `sorbet`, `tapioca` and `steep` in the versions of `typecheck/Gemfile.lock`.
2. It runs `tapioca configure` and `tapioca gem` there, and checks that the RBI of Faraday has signatures
   (`typecheck/user_check/check_rbi.rb`). It also fails if the RBI has the note on why a file is not
   `typed: strict` (put such a note at the end of the file: Tapioca copies the comments above a class into the
   RBI, even after a blank line). Then it checks the hand-written signatures
   (`typecheck/user_check/check_fallback_rbi.rb`): each method of `rbi/faraday.rbi` must exist in the gem, have no
   comment signature in `lib/`, and have its signature in the RBI (Tapioca drops it without a word when the
   parameter list differs from the code). No public method may be left without a signature. The annotations that
   `tapioca init` pulls from GitHub are left out, so that only our own signatures are tested.
3. It runs a plain `srb tc` (no flag for RBS comments) on the samples in `typecheck/user_check/`:
   * `valid/*.rb` is documented usage (README and `docs/`), written like a user's code, and must have no error.
   * `invalid/*.rb` is wrong usage. A trailing `# error: 7003` comment (optionally followed by a part of the
     message) says which error Sorbet must report on that line: one error per line, so put each wrong call on
     its own line. The check fails when one is missing and when Sorbet reports any other error, so an unrelated
     error cannot make it pass.
4. It checks the gem as an RBS user would (`typecheck/user_check/steep_check.rb`): `rbs collection install` in the
   app must take Faraday's signatures from the gem's `sig/` (not from ruby/gem_rbs_collection), then
   [Steep](https://github.com/soutaro/steep) checks the same samples at its default level. A valid sample must have no
   diagnostic, and each line of an invalid sample that has a `# error:` comment must have at least one (Steep's
   messages differ from Sorbet's, so only the line is compared). The samples define a few classes and use Sorbet's
   `sig` blocks: Steep reads their types from `typecheck/user_check/samples.rbs`, which also has a small stand-in for
   `T::Sig`. Add a class or a method there when a new sample defines one. When Steep reports a wrong error on the line
   after the one Sorbet reports, write the sample on one line (see `BrokenMiddleware#status_only`), and when Steep
   can't follow a valid sample, end the line with `# steep:ignore <Diagnostic>`.

Run it with `--keep` to look at the app afterwards. Add a sample when you add or change a signature that users call:
a valid one for the documented way to call it, and an invalid one for the mistake the signature is there to catch.
If a valid sample fails, the signature is too strict (or the export lost it): fix the signature, not the sample.
The samples are not part of the gem, and `srb tc` of `lib/` does not read them.

The check runs the versions of Sorbet and Tapioca locked in `typecheck/Gemfile.lock`, and no others. Users need
Tapioca 0.20 or later: it requires Sorbet 0.6.12698 and `rbi` 0.4.1, the first versions that understand
`T::Module[...]` (what `Module[untyped]` in a signature becomes) and that merge the signatures of `rbi/faraday.rbi`
for the methods that take `...`. `typecheck/Gemfile` asks for that version, so that the lockfile cannot go below it.

#### RBS signatures (`sig/`)

RBS and Steep users can't read Sorbet's RBS comments, so the gem also ships `sig/faraday.rbs`.
It is generated, never written by hand: change the `#:` comments in `lib/` (or `rbi/faraday.rbi`), then run

```bash
$ ruby typecheck/rbs/generate
```

and commit `sig/faraday.rbs` with your change. Like `typecheck/user_check/run`, it needs Ruby 3.3 or later and network
access, but not the `typecheck/Gemfile` bundle (about 20 seconds). It makes the RBI that Tapioca makes for users
(`typecheck/gem_app.rb`, shared with the user check), prints it as RBS with the `rbi` gem
(`typecheck/rbs/rbi_to_rbs.rb`, which works around [Shopify/rbi#689](https://github.com/Shopify/rbi/issues/689)),
and validates the result with RBS 4 and RBS 3.0, against the stdlib libraries listed in `sig/manifest.yaml`. Add a
library there when a signature starts using one (`rbs validate` reports an unknown type).
CI runs it with `--check`, which fails when `sig/faraday.rbs` is out of date.

[Steep](https://github.com/soutaro/steep) then checks `lib/` against `sig/faraday.rbs`, at its default level
without the warning for empty `[]` and `{}` literals (see the [`Steepfile`](../Steepfile)):

```bash
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec steep check
```

Steep and Sorbet don't read the code the same way, so a few places need a word for Steep:

* Steep doesn't know Sorbet's casts (`#: as !nil`, `#: as untyped`, `#: as SomeType`). Give the local a Steep
  annotation on the line above: `# @type var response: Response`, then `response = env.response #: as !nil`.
* Steep reads a trailing `#: Type` as a type assertion, so a method that returns `@x ||= value #: Type?` or a cast
  value directly fails with `MethodBodyTypeMismatch`. End its `def` line with
  `# steep:ignore MethodBodyTypeMismatch`. Never put a comment line between the `#:` signature and the `def`.
* For anything else Steep can't follow (narrowing after `respond_to?` or after a check of a method's result, the
  stdlib signature of `NameError.new`), end the line with `# steep:ignore <Diagnostic>`, or wrap it in
  `# steep:ignore:start` and `# steep:ignore:end` when the line already ends with a `#:` comment.
  Fix the code or the signature instead when Steep found a real mistake.

Last, the unit specs check the signatures against what the code does (CI job "RBS at runtime"):

```bash
$ bundle exec ruby typecheck/rbs/runtime_check
```

It runs `rspec` without `spec/integration` under [RBS::Test](https://github.com/ruby/rbs/blob/master/docs/sigs.md),
which checks the arguments, the block and the value of every call of a Faraday method against `sig/faraday.rbs`.
The specs also build objects that users never see (an `Env` with nothing set) and pass wrong values on purpose, so
`typecheck/rbs/runtime_exceptions.yml` lists the mismatches that are expected, grouped by reason. The check fails on
any other mismatch, and on an entry that no call needs any more. When it reports a call that user code can make, fix
the signature (or the code); add an entry only for a call that only the specs make, in the group that explains it.
A spec that compares method or block objects (`equal(block)`, `Method#parameters`) can't pass under RBS::Test,
which wraps them: tag it `:no_rbs_test`.
With those oldest versions the RBI was measured to be the same, and the samples give one false error, a Sorbet bug
that 0.6.12743 fixed (`proxy&.update(uri: ...)` in `valid/request_options.rb`).


### Integration Tests

The specs in `spec/integration/` exercise Faraday's options classes (`RequestOptions`, `SSLOptions`,
`ProxyOptions`, `ConnectionOptions` and `Env`) with real HTTP requests, so that refactorings of the
options can be checked for backward compatibility. They are not part of `bundle exec rake`, and run in
their own [GitHub Actions workflow](workflows/integration-tests.yml) on every pull request.

The workflow runs on the same Ruby versions as the main CI, each inside a `ruby` container next to a few service containers, which are reachable by name:

| Service      | URL                    | Used for                                         |
|--------------|------------------------|--------------------------------------------------|
| `httpbin`    | `http://httpbin`       | Echo, delay, status and streaming endpoints       |
| `proxy`      | `http://proxy:8080`    | Forward proxy (mitmproxy)                         |
| `auth-proxy` | `http://auth-proxy:8080` | Forward proxy requiring the `user` / `p@ss word` credentials |

A service container cannot be built from the repository, so what needs per-run configuration runs in
the rspec process instead: `spec/support/integration/` generates a throwaway CA and certificates in
memory (`TestPKI`) and serves HTTPS with them (`TLSServer`). Never commit certificates or keys.

The URLs can be overridden with the `HTTPBIN_URL`, `PROXY_URL` and `AUTH_PROXY_URL` environment variables.

#### Running them locally

The simplest way is `bin/integration-tests` (which needs Docker). It starts the same service containers as the
workflow on a private network, runs the specs in a `ruby` container next to them and cleans up afterwards.
It accepts rspec arguments, e.g. `bin/integration-tests spec/integration/options/env_integration_spec.rb`, and runs on Ruby 4.0 unless `RUBY_VERSION` is set (e.g. `RUBY_VERSION=3.0 bin/integration-tests`).

```bash
$ bin/integration-tests
```

[act](https://github.com/nektos/act) can't run the workflow because it doesn't support the `command` key of service containers.

The specs that only need httpbin (everything except `proxy_options_integration_spec.rb`) can also run
directly against a local httpbin:

```bash
$ docker run --rm -p 8099:80 kennethreitz/httpbin
$ HTTPBIN_URL=http://localhost:8099 COVERAGE=false bundle exec rspec spec/integration
```

`COVERAGE=false` keeps SimpleCov from enforcing the coverage thresholds, which make no sense for a subset of specs.

#### Adding integration tests

1. Add a `spec/integration/options/<name>_integration_spec.rb` file. Don't add
   `type: :integration` yourself: files in `spec/integration/` are tagged automatically from their location,
   which also includes the helpers and disables WebMock for them.
2. Use the helpers from `spec/support/integration_helper.rb`, e.g. `httpbin_connection(options)`.
3. Test behavior through real requests and assert on what the server saw (httpbin echoes the request),
   not on Faraday internals. Each example must be independent of the others.
4. If a scenario needs a server that can't be an off-the-shelf service container, add a small helper
   under `spec/support/integration/` and start/stop it from the spec (see `ssl_options_integration_spec.rb`).
5. If you add or change a service container, update the readiness checks in the workflow as well.


### New Features

When adding a feature in Faraday:

1. also add tests to cover your new feature.
2. if the feature is for an adapter, the **attempt** must be made to add the same feature to all other adapters as well.
3. start opening an issue describing how the new feature will work, and only after receiving
the green light by the core team start working on the PR.


### New Middleware & Adapters

We prefer new adapters and middlewares to be added **as separate gems**. We can link to such gems from this project.

This goes for the [faraday_middleware][] project as well.

We encourage adapters that:

1. support SSL & streaming;
1. are proven and may have better performance than existing ones; or
1. have features not present in included adapters.


### API Documentation

The API docs on [rubydoc.info][apidoc] are made by [YARD](https://yardoc.org) from the comments in `lib/`.
Document every public method with a description and YARD tags (`@param`, `@return`, `@yield`, `@example`,
`@raise`...). Write each type once, in the type signature: the tags only describe.

```ruby
# Makes a GET HTTP request without a body.
#
# @param url the base URL of the request, or a path relative to the URL of the connection
# @param params the query parameters, unencoded
# @example
#   conn.get '/items', { page: 1 }
# @yield for further request customizations
#: (?(String | URI::Generic)? url, ?Hash[String | Symbol, untyped]? params) ?{ (Request) -> void } -> Response
def get(url = nil, params = nil, &block)
```

YARD doesn't understand the RBS comments (`#:` and `#|`) by itself.
`.yardopts` loads [`yard/rbs_comments.rb`](../yard/rbs_comments.rb), which takes the signature out of the
description, shows it in a "Signature" section, and gives the tags its types: the docs above list `url` as
`(String, URI::Generic, nil)`, `@yield` as `(Request)` and add `@return (Response)`. A parameter or a return
value without a tag is listed too, so leave out a tag that would have nothing to say.

A tag keeps a type of its own only where the signature accepts any object (`untyped` or `Object`), to say what
kind of object works, such as `@param params [Hash, #to_hash]`. Sorbet's RBS comments have no interfaces,
so the signature can't say it. A type that says no more than `untyped`, such as `[Object, nil]` or
`[Array<Object>]` for `*untyped args`, is a repeated type too. A method without a comment signature (see
`rbi/faraday.rbi` above) gets its signature, and its types, from the generated `sig/faraday.rbs`: its tags
only describe too.

```bash
# Build the docs in doc/, then open doc/index.html
$ bundle exec yard doc

# The checks of the CI workflow: tags that YARD can't read, warnings
# (e.g. a link to an unknown method), and the signatures in the docs
$ bundle exec yard-junk --path lib
$ bundle exec yard doc --fail-on-warning
$ bundle exec ruby yard/check.rb
```

`yard/check.rb` fails when a signature shows up in a description, when a method with a signature has no
"Signature" section, and when a tag repeats a type of the signature. To remove the repeated types:

```bash
$ bundle exec ruby yard/remove_repeated_types.rb
```

YARD reads a bracket after the first word of a description as a type list: `@return certificate (Excon only)` is
invalid, and `yard doc --fail-on-warning` reports it. Rephrase the description.


### Specs

[`openspec/specs/`](../openspec/specs) describes Faraday's public interface at a high level, one capability per
folder. [OpenSpec](https://github.com/Fission-AI/OpenSpec) reads these files, but **you don't need OpenSpec to
contribute**: a plain pull request is welcome, and the specs are ordinary Markdown.

What you need to know:

* A refactor, a performance change, tests or docs need no spec change.
* When you add, remove or change a public class or method, or change what users see (an option, a default, an error),
  update the spec that owns it. Each spec lists the classes it owns in its `<!-- covers: -->` line. A requirement
  is a `### Requirement:` heading with a SHALL sentence, followed by at least one `#### Scenario:` with WHEN/THEN lines.
  If you are not sure how to write it, say so in the pull request and a maintainer will help.
* If you use an AI agent, the OpenSpec skills are in `.agents/skills/` (and `.claude/skills/`). The `openspec-validate`
  skill checks that the code still matches the specs. The other skills (`openspec-propose` and so on) are optional.
* The [Specs workflow](workflows/specs.yml) checks the format of the specs when `openspec/` changes. To run it
  locally (needs Node):

```bash
$ npx @fission-ai/openspec validate --all --strict
```

A method that must stay `public` in Ruby but is not meant for users should be tagged `# @api private`, so that
it is not treated as public interface.


### Changes to the Faraday Docs

The Faraday Docs are included in the Faraday repository, under the `/docs` folder and deployed to [GitHub Pages][website].
If you want to apply changes to it, please test it locally before opening your PR.
You can find more information in the [Faraday Docs README][docs], including how to preview changes locally.


[semver]:               https://semver.org/
[apidoc]:               https://www.rubydoc.info/github/lostisland/faraday
[changelog]:            https://github.com/lostisland/faraday/releases
[typechecking]:         https://lostisland.github.io/faraday/#/advanced/type-checking
[semver-signatures]:    https://lostisland.github.io/faraday/#/advanced/type-checking?id=semver-and-signatures
[faraday_middleware]:   https://github.com/lostisland/faraday_middleware
[website]:              https://lostisland.github.io/faraday
[docs]:                 ../docs/README.md
[Code of Conduct]:      ./CODE_OF_CONDUCT.md
