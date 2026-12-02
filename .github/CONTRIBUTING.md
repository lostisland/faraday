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
```


### Performance Checks

The [CI workflow](workflows/ci.yml) counts the objects that each hot path in `bench/cases.rb` allocates
per call. It fails if a count is above the baseline in `bench/allocations.yml`:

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

Faraday is type-checked with [Sorbet](https://sorbet.org) (see #1759). Type signatures are
[RBS comments](https://sorbet.org/docs/rbs-support) in `lib/`, like `#: (String) -> Integer` above a method,
so Faraday has no runtime dependency on Sorbet. Users get the signatures with Tapioca 0.17 or later,
see [Type Checking][typechecking] on the website.

The tools need Ruby 3.3 or later, so they have their own Gemfile, `typecheck/Gemfile`:

```bash
# Install the tools
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle install

# Type-check lib/
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec srb tc

# After a change to the runtime dependencies (in faraday.gemspec, and in typecheck/Gemfile too),
# regenerate their RBIs in sorbet/rbi/gems/
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec tapioca gem

# Check that the RBIs are up to date, and that the shims don't duplicate them
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec tapioca gem --verify
$ BUNDLE_GEMFILE=typecheck/Gemfile bundle exec tapioca check-shims
```

Tapioca and Spoom need a UTF-8 locale to read the non-ASCII comments of the gems. If a command fails on a
machine with another locale, set `LANG=C.UTF-8`.

#### Writing signatures

A signature is a `#:` comment on the line above the `def` (or the `attr_reader`, `attr_writer` or `attr_accessor`),
below its YARD comment:

```ruby
# @yield [Faraday::Request] for further request customizations
# @return [Faraday::Response]
#: (
#|   ?(String | URI::Generic)? url,
#|   ?Hash[String | Symbol, untyped]? params,
#|   ?Hash[String | Symbol, untyped]? headers
#| ) ?{ (Request) -> void } -> Response
def get(url = nil, params = nil, headers = nil, &block)
```

A long signature continues with `#|`.

* Every file in `lib/` starts with the sigil `# typed: true` (or `# typed: strict`), then
  `# frozen_string_literal: true`. Tapioca only reads the comments of files that have a sigil: without it,
  the signatures of the file never reach the users.
* Check your changes with `srb tc`. A new file starts at `typed: true`. To raise one to `typed: strict`, declare the instance
  variables by annotating the assignments that already exist (`@x = x #: Type`): do not add an assignment only to
  declare a variable, because it changes the behaviour of the object (`instance_variables`, `inspect`, `Marshal.dump`).
* A method that uses `yield` or `block_given?` needs an explicit `&block` parameter, so that the block can have a type.
* Do not use `sig {}`, `T::Sig`, `T.let`, `T.cast` or `T.must`: they need `sorbet-runtime`.
  Use the comment forms: `#: Type` after an assignment, and `#: as Type` or `#: as !nil` for a cast.
  Every cast needs a one-line comment that says why Sorbet cannot follow the code.
* Do not change what the code does to please Sorbet. Small edits that keep the behaviour are fine, if the specs and
  `bundle exec rake bench:allocations` stay the same.

A signature is a promise to the users of Faraday: a type that is too strict makes their type check fail on code that works.
So describe what the code accepts and returns today, from the code, the specs and the docs, and be wider when in doubt.

* Values that Faraday always sets before user code sees them (`Env#url`, `Request#headers`) are not nilable.
  Values that come from the response (`Env#status`, `Response#status`) and the members of the options classes are.
* Duck types, such as an app that responds to `#call`, a logger or a `params_encoder`, are `untyped`: there are no
  interfaces in this dialect. So is a method that has two shapes (`Connection#options`), because `.rb` files can't have overloads.
* Check the signatures against real usage: copy the examples of `docs/` and the README to a scratch file with `# typed: true`
  (outside the repository), and run `srb tc` on it. The examples must pass, and a wrong call must fail.

The full list of conventions, with the pitfalls that took us time, is in [`.ai/guidelines.md`](../.ai/guidelines.md).

#### Signatures and SemVer

Faraday follows SemVer for what the code does at runtime, not for its signatures (see
[SemVer and signatures][semver-signatures] on the website). A signature can become more accurate, and so stricter, in a minor
or patch release when it only describes what the code already does. List such a change in the release notes. A signature
change that comes with a change in behaviour follows the normal rules. So a pull request that makes a signature stricter
should say in its description that the code already behaved that way.

#### Dependencies and CI

The name of each RBI includes the version of its gem (e.g. `json@3.2.0.rbi`). So when Dependabot updates
`typecheck/Gemfile.lock`, CI fails until someone runs `tapioca gem` on the Dependabot branch and commits the new RBIs.

The [CI workflow](workflows/ci.yml) runs these checks on Ruby 4.0. Constants that Sorbet cannot find because
they come from optional gems (e.g. `ActiveSupport::Notifications`) are declared in `sorbet/rbi/shims/`.

#### Checking the gem as a user would

`srb tc` checks `lib/` against itself, with our own `sorbet/config`. Users get something else: they install
the gem, and Tapioca turns its RBS comments into `sorbet/rbi/gems/faraday@x.y.z.rbi`.
`typecheck/user_check/run` checks that part too, in a temporary directory (about 10 seconds, it needs Ruby 3.3 or
later and network access to rubygems.org, but not the `typecheck/Gemfile` bundle):

```bash
$ ruby typecheck/user_check/run
```

1. It builds the gem (`gem build faraday.gemspec`), unpacks it and makes a new app that depends on those files, with
   `sorbet` and `tapioca` in the versions of `typecheck/Gemfile.lock`.
2. It runs `tapioca configure` and `tapioca gem` there, and checks that the RBI of Faraday has signatures
   (`typecheck/user_check/check_rbi.rb`). It also fails if the RBI has `T::Module[` (what `Module[untyped]` in a
   signature becomes, which older versions of Sorbet do not understand: Tapioca then drops the whole signature),
   or the note on why a file is not `typed: strict` (put such a note at the end of the file: Tapioca copies the
   comments above a class into the RBI, even after a blank line). The annotations that `tapioca init` pulls from
   GitHub are left out, so that only our own signatures are tested.
3. It runs a plain `srb tc` (no flag for RBS comments) on the samples in `typecheck/user_check/`:
   * `valid/*.rb` is documented usage (README and `docs/`), written like a user's code, and must have no error.
   * `invalid/*.rb` is wrong usage. A trailing `# error: 7003` comment (optionally followed by a part of the
     message) says which error Sorbet must report on that line: one error per line, so put each wrong call on
     its own line. The check fails when one is missing and when Sorbet reports any other error, so an unrelated
     error cannot make it pass.

Run it with `--keep` to look at the app afterwards. Add a sample when you add or change a signature that users call:
a valid one for the documented way to call it, and an invalid one for the mistake the signature is there to catch.
If a valid sample fails, the signature is too strict (or the export lost it): fix the signature, not the sample.
The samples are not part of the gem, and `srb tc` of `lib/` does not read them.

The check runs the versions of Sorbet and Tapioca locked in `typecheck/Gemfile.lock`, and no others. Tapioca 0.17 is
the first version that exports the signatures. With it and the oldest Sorbet that it allows (0.5.11088), the RBI was
measured to have the signatures of readers and methods but not those of the attribute writers (483 signatures
against 545 with the locked versions), and the valid samples still pass.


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


### Changes to the Faraday Docs

The Faraday Docs are included in the Faraday repository, under the `/docs` folder and deployed to [GitHub Pages][website].
If you want to apply changes to it, please test it locally before opening your PR.
You can find more information in the [Faraday Docs README][docs], including how to preview changes locally.


[semver]:               https://semver.org/
[changelog]:            https://github.com/lostisland/faraday/releases
[typechecking]:         https://lostisland.github.io/faraday/#/advanced/type-checking
[semver-signatures]:    https://lostisland.github.io/faraday/#/advanced/type-checking?id=semver-and-signatures
[faraday_middleware]:   https://github.com/lostisland/faraday_middleware
[website]:              https://lostisland.github.io/faraday
[docs]:                 ../docs/README.md
[Code of Conduct]:      ./CODE_OF_CONDUCT.md
