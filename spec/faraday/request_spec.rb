# frozen_string_literal: true

RSpec.describe Faraday::Request do
  let(:conn) do
    Faraday.new(url: 'http://httpbingo.org/api',
                headers: { 'Mime-Version' => '1.0' },
                request: { oauth: { consumer_key: 'anonymous' } })
  end
  let(:http_method) { :get }
  let(:block) { nil }

  subject { conn.build_request(http_method, &block) }

  context 'when nothing particular is configured' do
    it { expect(subject.http_method).to eq(:get) }
    it { expect(subject.to_env(conn).ssl.verify).to be_falsey }
    it { expect(subject.to_env(conn).ssl.verify_hostname).to be_falsey }
  end

  it 'keeps existing and added headers when assigning the result of an in-place update' do
    updated = subject.headers.update('Accept' => 'application/json')
    subject.headers = updated

    expect(subject.headers['mime-version']).to eq('1.0')
    expect(subject.headers[:accept]).to eq('application/json')
  end

  it 'keeps existing and added params when assigning the result of an in-place update' do
    subject.params[:page] = 2
    updated = subject.params.update(limit: 10)
    subject.params = updated

    expect(subject.params).to eq('page' => 2, 'limit' => 10)
  end

  context 'when HTTP method is post' do
    let(:http_method) { :post }

    it { expect(subject.http_method).to eq(:post) }
  end

  context 'when setting the url on setup with a URI' do
    let(:block) { proc { |req| req.url URI.parse('foo.json?a=1') } }

    it { expect(subject.path).to eq(URI.parse('foo.json')) }
    it { expect(subject.params).to eq('a' => '1') }
    it { expect(subject.to_env(conn).url.to_s).to eq('http://httpbingo.org/api/foo.json?a=1') }
  end

  context 'when setting the url on setup with a protocol-relative URI' do
    let(:block) { proc { |req| req.url URI.parse('//evil.com/path?token=1') } }
    let(:url) { subject.to_env(conn).url }

    it { expect(url.host).to eq('httpbingo.org') }
    it { expect(url.path).to eq('/api///evil.com/path') }
    it { expect(url.query).to eq('token=1') }
  end

  context 'when setting the url on setup with a string path and params' do
    let(:block) { proc { |req| req.url 'foo.json', 'a' => 1 } }

    it { expect(subject.path).to eq('foo.json') }
    it { expect(subject.params).to eq('a' => 1) }
    it { expect(subject.to_env(conn).url.to_s).to eq('http://httpbingo.org/api/foo.json?a=1') }
  end

  context 'when setting the url on setup with a path including params' do
    let(:block) { proc { |req| req.url 'foo.json?b=2&a=1#qqq' } }

    it { expect(subject.path).to eq('foo.json') }
    it { expect(subject.params).to eq('a' => '1', 'b' => '2') }
    it { expect(subject.to_env(conn).url.to_s).to eq('http://httpbingo.org/api/foo.json?a=1&b=2') }
  end

  context 'when setting a header on setup with []= syntax' do
    let(:block) { proc { |req| req['Server'] = 'Faraday' } }
    let(:headers) { subject.to_env(conn).request_headers }

    it { expect(subject.headers['Server']).to eq('Faraday') }
    it { expect(headers['mime-version']).to eq('1.0') }
    it { expect(headers['server']).to eq('Faraday') }
  end

  context 'when setting the body on setup' do
    let(:block) { proc { |req| req.body = 'hi' } }

    it { expect(subject.body).to eq('hi') }
    it { expect(subject.to_env(conn).body).to eq('hi') }
  end

  context 'with global request options set' do
    let(:env_request) { subject.to_env(conn).request }

    before do
      conn.options.timeout = 3
      conn.options.open_timeout = 5
      conn.ssl.verify = false
      conn.proxy = 'http://proxy.com'
    end

    it { expect(subject.options.timeout).to eq(3) }
    it { expect(subject.options.open_timeout).to eq(5) }
    it { expect(env_request.timeout).to eq(3) }
    it { expect(env_request.open_timeout).to eq(5) }

    context 'and per-request options set' do
      let(:block) do
        proc do |req|
          req.options.timeout = 10
          req.options.boundary = 'boo'
          req.options.oauth[:consumer_secret] = 'xyz'
          req.options.context = {
            foo: 'foo',
            bar: 'bar'
          }
        end
      end

      it { expect(subject.options.timeout).to eq(10) }
      it { expect(subject.options.open_timeout).to eq(5) }
      it { expect(env_request.timeout).to eq(10) }
      it { expect(env_request.open_timeout).to eq(5) }
      it { expect(env_request.boundary).to eq('boo') }
      it { expect(env_request.context).to eq(foo: 'foo', bar: 'bar') }
      it do
        oauth_expected = { consumer_secret: 'xyz', consumer_key: 'anonymous' }
        expect(env_request.oauth).to eq(oauth_expected)
      end
    end
  end

  it 'supports marshal serialization' do
    copy = Marshal.load(Marshal.dump(subject))
    expect(copy.to_h.except(:options)).to eq(subject.to_h.except(:options))
    expect(copy.options.to_hash).to eq(subject.options.to_hash)
  end

  describe 'the constructor' do
    it 'sets every attribute to nil by default' do
      request = described_class.new

      expect(request.http_method).to be_nil
      expect(request.path).to be_nil
      expect(request.params).to be_nil
      expect(request.headers).to be_nil
      expect(request.body).to be_nil
      expect(request.options).to be_nil
    end

    it 'takes the attributes as positional arguments' do
      request = described_class.new(:post, 'a/b', { 'a' => '1' }, { 'X' => 'y' }, 'body', :options)

      expect(request.http_method).to eq(:post)
      expect(request.path).to eq('a/b')
      expect(request.params).to eq('a' => '1')
      expect(request.headers).to eq('X' => 'y')
      expect(request.body).to eq('body')
      expect(request.options).to eq(:options)
    end

    it 'takes only the HTTP method' do
      expect(described_class.new(:get).http_method).to eq(:get)
    end

    it 'raises an ArgumentError with more than six arguments' do
      expect { described_class.new(:get, nil, nil, nil, nil, nil, nil) }.to raise_error(ArgumentError)
    end
  end

  describe '.create' do
    it 'returns a request with the HTTP method' do
      request = described_class.create(:put)

      expect(request).to be_a(described_class)
      expect(request.http_method).to eq(:put)
      expect(request.path).to be_nil
    end

    it 'yields the request and returns it, not the result of the block' do
      yielded = nil
      request = described_class.create(:get) do |req|
        yielded = req
        :ignored
      end

      expect(yielded).to be_a(described_class)
      expect(request).to equal(yielded)
    end
  end

  describe 'readers and writers' do
    let(:request) { described_class.new }

    %i[http_method path body options].each do |attribute|
      it "reads and writes #{attribute}" do
        request.public_send(:"#{attribute}=", :value)

        expect(request.public_send(attribute)).to eq(:value)
      end
    end

    it 'writes to the attribute, not to a header, with a writer' do
      request.headers = {}
      request.path = 'foo'

      expect(request.path).to eq('foo')
      expect(request.headers).to eq({})
    end
  end

  describe '#params=' do
    it 'stores the hash when there are no params yet' do
      request = described_class.new
      hash = { 'a' => '1' }
      request.params = hash

      expect(request.params).to equal(hash)
    end

    it 'replaces the content of the existing params, keeping their class' do
      params = Faraday::Utils::ParamsHash.new
      params['old'] = '1'
      request = described_class.new(:get, nil, params)
      request.params = { 'new' => '2' }

      expect(request.params).to equal(params)
      expect(request.params).to be_a(Faraday::Utils::ParamsHash)
      expect(request.params.to_hash).to eq('new' => '2')
    end
  end

  describe '#headers=' do
    it 'stores the hash when there are no headers yet' do
      request = described_class.new
      hash = { 'A' => '1' }
      request.headers = hash

      expect(request.headers).to equal(hash)
    end

    it 'replaces the content of the existing headers, keeping their class' do
      headers = Faraday::Utils::Headers.new('Old' => '1')
      request = described_class.new(:get, nil, nil, headers)
      request.headers = { 'New' => '2' }

      expect(request.headers).to equal(headers)
      expect(request.headers).to be_a(Faraday::Utils::Headers)
      expect(request.headers.to_hash).to eq('New' => '2')
    end
  end

  describe '#[] and #[]=' do
    let(:request) { described_class.new(:get, 'path', nil, Faraday::Utils::Headers.new) }

    it 'writes and reads headers, not attributes' do
      request['Accept'] = 'text/plain'
      request[:path] = 'header value'

      expect(request['Accept']).to eq('text/plain')
      expect(request.headers['Accept']).to eq('text/plain')
      expect(request['path']).to eq('header value')
      expect(request.path).to eq('path')
    end

    it 'looks headers up case-insensitively' do
      request['Content-Type'] = 'a'

      expect(request['content-type']).to eq('a')
    end
  end

  describe '#url' do
    let(:request) do
      described_class.new(:get, nil, Faraday::Utils::ParamsHash.new, Faraday::Utils::Headers.new,
                          nil, Faraday::RequestOptions.new)
    end

    it 'sets the path and merges the query of a string and the params' do
      request.url('foo?a=1#anchor', 'b' => '2')

      expect(request.path).to eq('foo')
      expect(request.params.to_hash).to eq('a' => '1', 'b' => '2')
    end

    it 'sets the path and the query of a URI' do
      request.url(URI.parse('foo?a=1'))

      expect(request.path).to eq(URI.parse('foo'))
      expect(request.params.to_hash).to eq('a' => '1')
    end
  end

  describe '#to_env' do
    it 'builds an Env from the request and the connection' do
      conn = Faraday.new(url: 'http://example.test/api', headers: { 'A' => 'b' })
      request = conn.build_request(:post) do |req|
        req.url('items', 'q' => '1')
        req.body = 'payload'
        req.options.timeout = 7
      end
      env = request.to_env(conn)

      expect(env).to be_a(Faraday::Env)
      expect(env.method).to eq(:post)
      expect(env.url.to_s).to eq('http://example.test/api/items?q=1')
      expect(env.request_body).to eq('payload')
      expect(env.request_headers['A']).to eq('b')
      expect(env.request).to equal(request.options)
      expect(env.request_headers).to equal(request.headers)
      expect(env.ssl).to equal(conn.ssl)
    end
  end

  describe 'marshal serialization' do
    # Marshal.dump of a request built by Faraday 2.16.0.beta1, when Request was
    # still a Struct. It has to stay loadable, and a dump has to stay
    # identical, so that older versions can load it too.
    let(:dumped) do
      'BAhVOhVGYXJhZGF5OjpSZXF1ZXN0ews6EGh0dHBfbWV0aG9kOglwb3N0Oglib2R5SSIJYm9keQY6BkVUOgxoZWFkZXJzewZJIgZYBjsJVEkiBnkGOwlUOglwYXRoSSIIYS9iBjsJVDoLcGFyYW1zewZJIgZhBjsJVEkiBjEGOwlUOgxvcHRpb25zMA=='
    end
    let(:request) { described_class.new(:post, 'a/b', { 'a' => '1' }, { 'X' => 'y' }, 'body', nil) }

    it 'loads a request dumped by an earlier version' do
      loaded = Marshal.load(dumped.unpack1('m')) # rubocop:disable Security/MarshalLoad -- a fixture in this file

      expect(loaded).to be_a(described_class)
      expect(loaded.http_method).to eq(:post)
      expect(loaded.path).to eq('a/b')
      expect(loaded.params).to eq('a' => '1')
      expect(loaded.headers).to eq('X' => 'y')
      expect(loaded.body).to eq('body')
      expect(loaded.options).to be_nil
    end

    it 'dumps the same bytes as an earlier version' do
      expect(Marshal.dump(request)).to eq(dumped.unpack1('m'))
    end

    it 'dumps a hash with the six attributes' do
      expect(request.marshal_dump).to eq(
        http_method: :post, body: 'body', headers: { 'X' => 'y' }, path: 'a/b', params: { 'a' => '1' }, options: nil
      )
    end

    it 'restores every attribute with marshal_load' do
      request = described_class.new
      request.marshal_load(http_method: :get, body: 'b', headers: { 'H' => '1' }, path: 'p', params: { 'a' => '1' },
                           options: :options)

      expect(request.to_h).to eq(http_method: :get, path: 'p', params: { 'a' => '1' }, headers: { 'H' => '1' },
                                 body: 'b', options: :options)
    end

    it 'round-trips a request built by a connection, with its headers, params and options' do
      conn = Faraday.new(url: 'http://example.test', headers: { 'A' => 'b' }, request: { timeout: 3 })
      original = conn.build_request(:post) do |req|
        req.url('items', 'q' => '1')
        req.body = 'payload'
      end
      copy = Marshal.load(Marshal.dump(original))

      expect(copy).to be_a(described_class)
      expect(copy.http_method).to eq(:post)
      expect(copy.path).to eq('items')
      expect(copy.params).to be_a(Faraday::Utils::ParamsHash)
      expect(copy.params.to_hash).to eq('q' => '1')
      expect(copy.headers).to be_a(Faraday::Utils::Headers)
      expect(copy.headers['a']).to eq('b')
      expect(copy.body).to eq('payload')
      expect(copy.options).to be_a(Faraday::RequestOptions)
      expect(copy.options.timeout).to eq(3)
      expect(copy.to_env(conn).url.to_s).to eq('http://example.test/items?q=1')
    end

    it 'keeps working after a loaded request is changed' do
      copy = Marshal.load(Marshal.dump(request))
      copy.params = { 'b' => '2' }
      copy['X'] = 'z'

      expect(copy.params).to eq('b' => '2')
      expect(copy.headers).to eq('X' => 'z')
      expect(request.headers).to eq('X' => 'y')
    end
  end

  describe 'value equality' do
    let(:headers) { Faraday::Utils::Headers.new('A' => 'b') }

    def build(http_method = :get, headers = self.headers)
      described_class.new(http_method, 'path', { 'a' => '1' }, headers, 'body', nil)
    end

    it 'is equal when every attribute is equal' do
      expect(build).to eq(build)
      expect(build).to eql(build)
      expect(build.hash).to eq(build.hash)
    end

    it 'is not equal when an attribute differs' do
      expect(build).not_to eq(build(:post))
      expect(build).not_to eql(build(:post))
      expect(build).not_to eq(build(:get, Faraday::Utils::Headers.new('A' => 'c')))
    end

    it 'is not equal to an object of another class' do
      expect(build).not_to eq(build.to_h)
      expect(build).not_to eq(nil)
    end

    it 'can be used to find the request in a hash' do
      expect({ build => 1 }[build]).to eq(1)
    end

    it 'compares options objects by identity, like the options classes do' do
      with_options = ->(options) { described_class.new(:get, nil, nil, nil, nil, options) }

      expect(with_options.call(Faraday::RequestOptions.new(timeout: 1)))
        .not_to eq(with_options.call(Faraday::RequestOptions.new(timeout: 1)))
      shared = Faraday::RequestOptions.new(timeout: 1)
      expect(with_options.call(shared)).to eq(with_options.call(shared))
    end
  end

  describe 'Struct-style readers kept for compatibility' do
    let(:request) { described_class.new(:get, 'p', { 'a' => '1' }, { 'H' => '1' }, 'b', :options) }

    it 'returns the attributes with #to_h, nil included' do
      expect(described_class.new(:get).to_h).to eq(
        http_method: :get, path: nil, params: nil, headers: nil, body: nil, options: nil
      )
      expect(request.to_h).to eq(
        http_method: :get, path: 'p', params: { 'a' => '1' }, headers: { 'H' => '1' }, body: 'b', options: :options
      )
    end

    it 'returns the attribute names with the class method .members' do
      expect(described_class.members).to eq(%i[http_method path params headers body options])
    end

    it 'returns a new array with .members' do
      described_class.members << :other

      expect(described_class.members).to eq(%i[http_method path params headers body options])
    end
  end

  describe 'copies' do
    it 'duplicates the attributes without copying the nested objects' do
      request = described_class.new(:get, 'p', { 'a' => '1' }, { 'H' => '1' }, 'b', nil)
      copy = request.dup
      copy.path = 'other'

      expect(request.path).to eq('p')
      expect(copy.params).to equal(request.params)
      expect(copy.headers).to equal(request.headers)
    end
  end
end
