# Type Checking

Faraday ships with type signatures, so a type checker can find mistakes in the way your code calls Faraday
before you run it.
They work with [Sorbet](https://sorbet.org), a type checker for Ruby.
Faraday doesn't ship `.rbs` files for RBS or Steep yet, see [RBS and Steep](/advanced/type-checking?id=rbs-and-steep).

The signatures are comments in Faraday's source code, like `#: (String) -> Integer` above a method.
That means:

* Faraday has no runtime dependency on Sorbet, and it does not load `sorbet-runtime`.
* Nothing changes if you don't use a type checker. The Ruby versions Faraday supports stay the same.
* The signatures are part of the gem. You don't download them from anywhere else.

## Sorbet

Sorbet doesn't read the comments in a gem by itself. [Tapioca](https://github.com/Shopify/tapioca) does.
It makes an RBI file for each gem: a file of type definitions that Sorbet reads, and that you commit to your project.
When Tapioca makes the RBI of Faraday, it turns the comments into signatures.

Tapioca 0.17 is the first version that exports Faraday's signatures.
With an older Tapioca, the RBI has the method definitions but no signatures:
Sorbet knows which methods exist, but it can't check the arguments or the return values.
Old Tapioca releases don't run with current Sorbet releases, and this has nothing to do with Faraday,
so keep Tapioca and Sorbet up to date together.
Tapioca also has its own minimum Ruby version, higher than Faraday's, see [its README](https://github.com/Shopify/tapioca#readme).
This only matters for the project that makes the RBI.

Nothing needs to be enabled in your `sorbet/config` for Faraday's signatures.
The RBI is plain Sorbet code, and you don't need the flag for RBS comments.

### Setting it up

In a new project, add `sorbet` and `tapioca` to your Gemfile, and let Tapioca set everything up:

```ruby
# Gemfile
group :development do
  gem 'sorbet', require: false
  gem 'tapioca', require: false
end
```

```bash
$ bundle install
$ bundle exec tapioca init
```

`tapioca init` makes the RBI of every gem in your bundle, Faraday included, in `sorbet/rbi/gems/`.
In a project that already uses Sorbet, you only need the second part, and the RBI of Faraday comes with the others:

```bash
$ bundle exec tapioca gem
```

Then check a file that has the sigil `# typed: true` (or a higher one).
The sigil is the comment at the top of a file that tells Sorbet how strictly to check it.

```ruby
# typed: true

require 'faraday'

conn = Faraday.new('https://api.example.com')

conn.get(123)

response = conn.get('/users')
puts response.status + 1

conn.unknown_method
```

```bash
$ bundle exec srb tc
lib/example.rb:7: Expected `T.nilable(T.any(String, URI::Generic))` but found `Integer(123)` for argument `url` https://srb.help/7002
lib/example.rb:10: Method `+` does not exist on `NilClass` component of `T.nilable(Integer)` https://srb.help/7003
lib/example.rb:12: Method `unknown_method` does not exist on `Faraday::Connection` https://srb.help/7003
Errors: 3
```

The second error is there because a response has no status until the adapter has answered,
see [Nil and the request and response sides](/advanced/type-checking?id=nil-and-the-request-and-response-sides).
`T.nilable(Integer)` means "an `Integer` or `nil`".

!> `tapioca init` also downloads `sorbet/rbi/annotations/faraday.rbi`, a short file of signatures for Faraday that the
[rbi-central](https://github.com/Shopify/rbi-central) project keeps. It repeats a few methods of the `Faraday` module.
When we tried both files, Sorbet used the signatures of the gem. You can delete the file if you want to use the gem's
signatures only.

### After you upgrade Faraday

The name of the RBI includes the version of the gem (`faraday@x.y.z.rbi`).
After you update Faraday, make the RBI again and commit the result:

```bash
$ bundle update faraday
$ bundle exec tapioca gem
```

To make sure that the RBIs in your repository match your `Gemfile.lock`, for example in CI, run
`bundle exec tapioca gem --verify`.

A new Faraday version can bring new type errors in code that still works,
see [SemVer and signatures](/advanced/type-checking?id=semver-and-signatures).

## Writing your own middleware

Sorbet doesn't know the type of the arguments that Faraday passes to your methods, so say it yourself with a `sig`.
Faraday's signatures need no `sorbet-runtime`, but a `sig` block runs in your own code:
add `gem 'sorbet-runtime'` to your Gemfile (outside the `development` group, because the middleware also loads in production).
If you write RBS comments in your own code instead of `sig` blocks, you don't need it.

```ruby
# typed: true

require 'faraday'
require 'sorbet-runtime'

class RequestIdMiddleware < Faraday::Middleware
  extend T::Sig

  sig { params(env: Faraday::Env).void }
  def on_request(env)
    env.request_headers['X-Request-Id'] = 'abc-123'
  end

  sig { params(env: Faraday::Env).void }
  def on_complete(env)
    status = env.status
    puts 'failed' if status && status >= 400
  end
end
```

## What is typed

The public API has signatures: `Faraday`, `Connection`, `Request`, `Response`, `Env`, the options classes,
`Middleware`, `Adapter`, the built-in middleware, the test adapter and the errors.
Some methods are exported without a signature, see [Known limits](/advanced/type-checking?id=known-limits).

The signatures describe what Faraday accepts and returns now. When in doubt, they are wider rather than stricter.

### Nil and the request and response sides

Faraday sets the values of the request before your code can see them, so the request side of the types is not nilable
(a nilable value can be `nil`): `env.url.host` and `request.headers['X'] = 'y'` type-check as they are.
The values that come from the response are `nil` until the adapter has answered, so they are nilable:
`Env#status`, `Env#response_headers`, `Env#reason_phrase`, `Env#response`, and `Response#status`, `Response#reason_phrase`
and `Response#url`.
Members of the options classes, such as `RequestOptions#timeout`, are nilable too, because unset is their normal state.

An `Env` or a `Request` that you build by hand (`Faraday::Env.new`, `Faraday::Request.new`) can hold `nil`
where the signature says otherwise. This happens in tests, mostly.

## Known limits

Some types are looser than the code, or stricter than you may expect.
`untyped` is the type that Sorbet doesn't check: a value of that type accepts any call.

* **Duck types are `untyped`.** The signatures can't describe "anything that responds to `#call`". That is why the `app` of a
  middleware, a logger, an instrumenter, a `params_encoder` and anything that only needs `#to_hash` are `untyped`.
* **`Connection#options` is `untyped`.** The method sends an `OPTIONS` request when you give it a URL, and returns the connection
  options when you don't. Sorbet can't describe both, so `conn.options.timeout = 'five'` is not reported.
* **URLs are `String` or `URI::Generic`.** A URL parameter such as the first argument of `conn.get` takes a `String` or a
  `URI::Generic` (`URI::HTTP` and the other classes of the standard library).
  An object of another URI class, such as `Addressable::URI`, is reported by the type check when Sorbet knows its type,
  although Faraday accepts it. Call `to_s` on it to pass the check.
* **Headers have `String` keys and `untyped` values.** `Response#headers`, `Request#headers`, `Connection#headers` and the
  headers of an `Env` are a `Faraday::Utils::Headers`. Its own lookups (`[]`, `[]=`, `fetch`, `key?`, `delete`, `dig`) also
  take a `Symbol`, as in `response.headers[:content_type]`. The methods it inherits from `Hash` as they are, such as
  `values_at`, only find the exact `String`, so the type check reports a `Symbol` there.
* **Constants have no element types.** Tapioca exports a constant such as `Faraday::Connection::METHODS` as a plain `Set`,
  whatever Faraday's source says, so `METHODS.include?('get')` is not reported.
* **`Error#response` and `Middleware#options` are `untyped`.** Both can hold more than one kind of object.
* **The block of a stub in the test adapter returns `Array[untyped]`**: the status, the headers and the body.
* **Some methods are exported without a signature.** Calls to them are not checked, so they never give a false error.
  These are the module functions of `Faraday::Utils` (`Faraday::Utils.parse_query` and the others);
  the methods that Faraday defines as aliases or delegators (`Connection#use`, `#request`, `#response`, `#adapter`, `#host`,
  `#port`, `#scheme`, `#path_prefix`, `Response#[]`, `ProxyOptions#host`, `Utils::Headers#key?`, `#update` and `#store`);
  and the `RackBuilder` methods that pass their arguments on (`use`, `request`, `response`, `insert` and the like).
* **With Tapioca 0.17.0 and the oldest Sorbet it allows, the writers of attributes have no signature.**
  The writers are methods such as `timeout=`, `verify=` and `Env#status=`.
  We measured 487 signatures, against 545 with Sorbet 0.6.13737 and Tapioca 0.20.0.
* **Sorbet's support for RBS comments is experimental.** Faraday uses it in its own source, so a change in how Sorbet reads
  them can need a change in Faraday. It doesn't affect you as a user, because Tapioca makes plain Sorbet signatures from them.

## RBS and Steep

[RBS](https://github.com/ruby/rbs) is Ruby's own language for types, and [Steep](https://github.com/soutaro/steep)
is a type checker that reads RBS files.
Faraday doesn't ship `.rbs` files yet. The work is tracked in [the issue about type checking](https://github.com/lostisland/faraday/issues/1759).
The types of the [ruby/gem_rbs_collection](https://github.com/ruby/gem_rbs_collection) project keep working.

## SemVer and signatures

Faraday follows [Semantic Versioning](https://semver.org/) for **what the code does when it runs**.
The signatures are not part of that promise.

This means:

* A signature can get more accurate, and so stricter, in a minor or patch release, when it only describes what the code
  already does. For example, a method that has always returned a `String` or `nil`, but was typed `untyped`, can get the
  signature `String?`. Such changes are listed in the release notes.
* A signature change that comes with a change in behaviour follows the normal rules: a breaking change
  waits for a major release.
* When you upgrade Faraday and make the RBI again, your type check may report new errors in code that still runs correctly.
  Fix them in your code. If you think the signature is wrong, [report it](/advanced/type-checking?id=reporting-a-wrong-signature).

If you need to stay on the signatures of a given version, pin Faraday to it in your `Gemfile`, like you would for any gem.

## Reporting a wrong signature

If Sorbet reports an error on a call that works, or doesn't report one on a call that can't work,
[open an issue](https://github.com/lostisland/faraday/issues/new) with:

* the code that fails to type-check, as short as you can make it,
* the error message from `srb tc`,
* the versions of Faraday, Sorbet and Tapioca (`bundle list | grep -E "faraday|sorbet|tapioca"`).
