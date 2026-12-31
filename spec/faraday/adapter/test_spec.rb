# frozen_string_literal: true

RSpec.describe Faraday::Adapter::Test do
  let(:stubs) do
    described_class::Stubs.new do |stub|
      stub.get('http://domain.test/hello') do
        [200, { 'Content-Type' => 'text/html' }, 'domain: hello']
      end

      stub.get('http://wrong.test/hello') do
        [200, { 'Content-Type' => 'text/html' }, 'wrong: hello']
      end

      stub.get('http://wrong.test/bait') do
        [404, { 'Content-Type' => 'text/html' }]
      end

      stub.get('/hello') do
        [200, { 'Content-Type' => 'text/html' }, 'hello']
      end

      stub.get('/method-echo') do |env|
        [200, { 'Content-Type' => 'text/html' }, env[:method].to_s]
      end

      stub.get(%r{\A/resources/\d+(?:\?|\z)}) do
        [200, { 'Content-Type' => 'text/html' }, 'show']
      end

      stub.get(%r{\A/resources/(specified)\z}) do |_env, meta|
        [200, { 'Content-Type' => 'text/html' }, "show #{meta[:match_data][1]}"]
      end
    end
  end

  let(:connection) do
    Faraday.new do |builder|
      builder.adapter :test, stubs
    end
  end

  let(:response) { connection.get('/hello') }

  context 'with simple path sets status' do
    subject { response.status }

    it { is_expected.to eq 200 }
  end

  context 'with simple path sets headers' do
    subject { response.headers['Content-Type'] }

    it { is_expected.to eq 'text/html' }
  end

  context 'with simple path sets body' do
    subject { response.body }

    it { is_expected.to eq 'hello' }
  end

  context 'with host points to the right stub' do
    subject { connection.get('http://domain.test/hello').body }

    it { is_expected.to eq 'domain: hello' }
  end

  describe 'can be called several times' do
    subject { connection.get('/hello').body }

    it { is_expected.to eq 'hello' }
  end

  describe 'can handle regular expression path' do
    subject { connection.get('/resources/1').body }

    it { is_expected.to eq 'show' }
  end

  describe 'can handle single parameter block' do
    subject { connection.get('/method-echo').body }

    it { is_expected.to eq 'get' }
  end

  describe 'can handle regular expression path with captured result' do
    subject { connection.get('/resources/specified').body }

    it { is_expected.to eq 'show specified' }
  end

  context 'with get params' do
    subject { connection.get('/param?a=1').body }

    before do
      stubs.get('/param?a=1') { [200, {}, 'a'] }
    end

    it { is_expected.to eq 'a' }
  end

  describe 'ignoring unspecified get params' do
    before do
      stubs.get('/optional?a=1') { [200, {}, 'a'] }
    end

    context 'with multiple params' do
      subject { connection.get('/optional?a=1&b=1').body }

      it { is_expected.to eq 'a' }
    end

    context 'with single param' do
      subject { connection.get('/optional?a=1').body }

      it { is_expected.to eq 'a' }
    end

    context 'without params' do
      subject(:request) { connection.get('/optional') }

      it do
        expect { request }.to raise_error(
          Faraday::Adapter::Test::Stubs::NotFound
        )
      end
    end
  end

  context 'with http headers' do
    before do
      stubs.get('/yo', 'X-HELLO' => 'hello') { [200, {}, 'a'] }
      stubs.get('/yo') { [200, {}, 'b'] }
    end

    context 'with header' do
      subject do
        connection.get('/yo') { |env| env.headers['X-HELLO'] = 'hello' }.body
      end

      it { is_expected.to eq 'a' }
    end

    context 'without header' do
      subject do
        connection.get('/yo').body
      end

      it { is_expected.to eq 'b' }
    end
  end

  describe 'different outcomes for the same request' do
    def make_request
      connection.get('/foo')
    end

    subject(:request) { make_request.body }

    before do
      stubs.get('/foo') { [200, { 'Content-Type' => 'text/html' }, 'hello'] }
      stubs.get('/foo') { [200, { 'Content-Type' => 'text/html' }, 'world'] }
    end

    context 'the first request' do
      it { is_expected.to eq 'hello' }
    end

    context 'the second request' do
      before do
        make_request
      end

      it { is_expected.to eq 'world' }
    end
  end

  describe 'yielding env to stubs' do
    subject { connection.get('http://foo.com/foo?a=1').body }

    before do
      stubs.get '/foo' do |env|
        expect(env[:url].path).to eq '/foo'
        expect(env[:url].host).to eq 'foo.com'
        expect(env[:params]['a']).to eq '1'
        expect(env[:request_headers]['Accept']).to eq 'text/plain'
        [200, {}, 'a']
      end

      connection.headers['Accept'] = 'text/plain'
    end

    it { is_expected.to eq 'a' }
  end

  describe 'params parsing' do
    subject { connection.get('http://foo.com/foo?a[b]=1').body }

    context 'with default encoder' do
      before do
        stubs.get '/foo' do |env|
          expect(env[:params]['a']['b']).to eq '1'
          [200, {}, 'a']
        end
      end

      it { is_expected.to eq 'a' }
    end

    context 'with nested encoder' do
      before do
        stubs.get '/foo' do |env|
          expect(env[:params]['a']['b']).to eq '1'
          [200, {}, 'a']
        end

        connection.options.params_encoder = Faraday::NestedParamsEncoder
      end

      it { is_expected.to eq 'a' }
    end

    context 'with flat encoder' do
      before do
        stubs.get '/foo' do |env|
          expect(env[:params]['a[b]']).to eq '1'
          [200, {}, 'a']
        end

        connection.options.params_encoder = Faraday::FlatParamsEncoder
      end

      it { is_expected.to eq 'a' }
    end
  end

  describe 'matching the query of a stub' do
    let(:connection) do
      Faraday.new(request: { params_encoder: params_encoder }) do |builder|
        builder.adapter :test, stubs
      end
    end

    urls = [
      '/query?ids[]=2&ids[]=1',
      '/query?id=2&id=1',
      '/query?users[][name]=b&users[][name]=a',
      '/query?b=1&a=2',
      '/query?return_to=/path?page=1'
    ]

    [Faraday::NestedParamsEncoder, Faraday::FlatParamsEncoder].each do |params_encoder|
      context "with #{params_encoder}" do
        let(:params_encoder) { params_encoder }

        urls.each do |url|
          it "finds the stub for #{url}" do
            stubs.get(url) { [200, {}, 'found'] }

            expect(connection.get(url).body).to eq('found')
          end
        end

        it 'does not match the values of an array in another order' do
          stubs.get('/query?ids[]=2&ids[]=1') { [200, {}, 'found'] }

          expect { connection.get('/query?ids[]=1&ids[]=2') }.to raise_error(described_class::Stubs::NotFound)
        end
      end
    end
  end

  describe 'raising an error if no stub was found' do
    describe 'for request' do
      subject(:request) { connection.get('/invalid') { [200, {}, []] } }

      it { expect { request }.to raise_error described_class::Stubs::NotFound }
    end

    describe 'for specified host' do
      subject(:request) { connection.get('http://domain.test/bait') }

      it { expect { request }.to raise_error described_class::Stubs::NotFound }
    end

    describe 'for request without specified header' do
      subject(:request) { connection.get('/yo') }

      before do
        stubs.get('/yo', 'X-HELLO' => 'hello') { [200, {}, 'a'] }
      end

      it { expect { request }.to raise_error described_class::Stubs::NotFound }
    end

    describe 'for request with a header the stub does not expect' do
      subject(:request) { connection.get('/yo', nil, 'X-HELLO' => 'bye') }

      before do
        stubs.get('/yo', 'X-HELLO' => 'hello') { [200, {}, 'a'] }
      end

      it 'includes the request headers in the error message' do
        expect { request }.to raise_error(described_class::Stubs::NotFound, /"X-HELLO" ?=> ?"bye"/)
      end
    end
  end

  describe 'for request with non default params encoder' do
    let(:connection) do
      Faraday.new(request: { params_encoder: Faraday::FlatParamsEncoder }) do |builder|
        builder.adapter :test, stubs
      end
    end
    let(:stubs) do
      described_class::Stubs.new do |stubs|
        stubs.get('/path?a=x&a=y&a=z') { [200, {}, 'a'] }
      end
    end

    context 'when all flat param values are correctly set' do
      subject(:request) { connection.get('/path?a=x&a=y&a=z') }

      it { expect(request.status).to eq 200 }
    end

    shared_examples 'raise NotFound when params do not satisfy the flat param values' do |params|
      subject(:request) { connection.get('/path', params) }

      context "with #{params.inspect}" do
        it { expect { request }.to raise_error described_class::Stubs::NotFound }
      end
    end

    it_behaves_like 'raise NotFound when params do not satisfy the flat param values', { a: %w[x] }
    it_behaves_like 'raise NotFound when params do not satisfy the flat param values', { a: %w[x y] }
    it_behaves_like 'raise NotFound when params do not satisfy the flat param values', { a: %w[x z y] } # NOTE: The order of the value is also compared.
    it_behaves_like 'raise NotFound when params do not satisfy the flat param values', { b: %w[x y z] }
  end

  describe 'strict_mode' do
    let(:stubs) do
      described_class::Stubs.new(strict_mode: true) do |stubs|
        stubs.get('/strict?a=12&b=xy', 'Authorization' => 'Bearer m_ck', 'X-C' => 'hello') { [200, {}, 'a'] }
        stubs.get('/with_user_agent?a=12&b=xy', authorization: 'Bearer m_ck', 'User-Agent' => 'My Agent') { [200, {}, 'a'] }
        stubs.get('/mixed_case?a=12&b=xy', 'content-type' => 'application/json') { [200, {}, 'a'] }
        stubs.get('/symbol_key?a=12&b=xy', 'Content-Type': 'application/json') { [200, {}, 'a'] }
      end
    end

    context 'when params and headers are exactly set' do
      subject(:request) { connection.get('/strict', { a: '12', b: 'xy' }, { authorization: 'Bearer m_ck', x_c: 'hello' }) }

      it { expect(request.status).to eq 200 }
    end

    context 'when params and headers are exactly set with a custom user agent' do
      subject(:request) { connection.get('/with_user_agent', { a: '12', b: 'xy' }, { authorization: 'Bearer m_ck', 'User-Agent' => 'My Agent' }) }

      it { expect(request.status).to eq 200 }
    end

    context 'when a stub header name differs in case from the request header' do
      subject(:request) { connection.get('/mixed_case', { a: '12', b: 'xy' }, { 'Content-Type' => 'application/json' }) }

      it { expect(request.status).to eq 200 }
    end

    context 'when a stub header name differs in case and the value differs' do
      subject(:request) { connection.get('/mixed_case', { a: '12', b: 'xy' }, { 'Content-Type' => 'text/plain' }) }

      it { expect { request }.to raise_error described_class::Stubs::NotFound }
    end

    context 'when a stub header name is a symbol with a dash' do
      subject(:request) { connection.get('/symbol_key', { a: '12', b: 'xy' }, { 'Content-Type' => 'application/json' }) }

      it { expect(request.status).to eq 200 }
    end

    shared_examples 'raise NotFound when params do not satisfy the strict check' do |params|
      subject(:request) { connection.get('/strict', params, { 'Authorization' => 'Bearer m_ck', 'X-C' => 'hello' }) }

      context "with #{params.inspect}" do
        it { expect { request }.to raise_error described_class::Stubs::NotFound }
      end
    end

    it_behaves_like 'raise NotFound when params do not satisfy the strict check', { a: '12' }
    it_behaves_like 'raise NotFound when params do not satisfy the strict check', { b: 'xy' }
    it_behaves_like 'raise NotFound when params do not satisfy the strict check', { a: '123', b: 'xy' }
    it_behaves_like 'raise NotFound when params do not satisfy the strict check', { a: '12', b: 'xyz' }
    it_behaves_like 'raise NotFound when params do not satisfy the strict check', { a: '12', b: 'xy', c: 'hello' }
    it_behaves_like 'raise NotFound when params do not satisfy the strict check', { additional: 'special', a: '12', b: 'xy', c: 'hello' }

    shared_examples 'raise NotFound when headers do not satisfy the strict check' do |path, headers|
      subject(:request) { connection.get(path, { a: 12, b: 'xy' }, headers) }

      context "with #{headers.inspect}" do
        it { expect { request }.to raise_error described_class::Stubs::NotFound }
      end
    end

    it_behaves_like 'raise NotFound when headers do not satisfy the strict check', '/strict', { authorization: 'Bearer m_ck' }
    it_behaves_like 'raise NotFound when headers do not satisfy the strict check', '/strict', { 'X-C' => 'hello' }
    it_behaves_like 'raise NotFound when headers do not satisfy the strict check', '/strict', { authorization: 'Bearer m_ck', 'x-c': 'Hi' }
    it_behaves_like 'raise NotFound when headers do not satisfy the strict check', '/strict', { authorization: 'Basic m_ck', 'x-c': 'hello' }
    it_behaves_like 'raise NotFound when headers do not satisfy the strict check', '/strict', { authorization: 'Bearer m_ck', 'x-c': 'hello', x_special: 'special' }
    it_behaves_like 'raise NotFound when headers do not satisfy the strict check', '/with_user_agent', { authorization: 'Bearer m_ck' }
    it_behaves_like 'raise NotFound when headers do not satisfy the strict check', '/with_user_agent', { authorization: 'Bearer m_ck', user_agent: 'Unknown' }
    it_behaves_like 'raise NotFound when headers do not satisfy the strict check', '/with_user_agent', { authorization: 'Bearer m_ck', user_agent: 'My Agent', x_special: 'special' }

    context 'when strict_mode is disabled' do
      before do
        stubs.strict_mode = false
      end

      shared_examples 'does not raise NotFound even when params do not satisfy the strict check' do |params|
        subject(:request) { connection.get('/strict', params, { 'Authorization' => 'Bearer m_ck', 'X-C' => 'hello' }) }

        context "with #{params.inspect}" do
          it { expect(request.status).to eq 200 }
        end
      end

      it_behaves_like 'does not raise NotFound even when params do not satisfy the strict check', { a: '12', b: 'xy' }
      it_behaves_like 'does not raise NotFound even when params do not satisfy the strict check', { a: '12', b: 'xy', c: 'hello' }
      it_behaves_like 'does not raise NotFound even when params do not satisfy the strict check', { additional: 'special', a: '12', b: 'xy', c: 'hello' }

      shared_examples 'does not raise NotFound even when headers do not satisfy the strict check' do |path, headers|
        subject(:request) { connection.get(path, { a: 12, b: 'xy' }, headers) }

        context "with #{headers.inspect}" do
          it { expect(request.status).to eq 200 }
        end
      end

      it_behaves_like 'does not raise NotFound even when headers do not satisfy the strict check', '/strict', { authorization: 'Bearer m_ck', 'x-c': 'hello' }
      it_behaves_like 'does not raise NotFound even when headers do not satisfy the strict check', '/strict', { authorization: 'Bearer m_ck', 'x-c': 'hello', x_special: 'special' }
      it_behaves_like 'does not raise NotFound even when headers do not satisfy the strict check', '/strict', { authorization: 'Bearer m_ck', 'x-c': 'hello', user_agent: 'Special Agent' }
      it_behaves_like 'does not raise NotFound even when headers do not satisfy the strict check', '/with_user_agent', { authorization: 'Bearer m_ck', user_agent: 'My Agent' }
      it_behaves_like 'does not raise NotFound even when headers do not satisfy the strict check', '/with_user_agent', { authorization: 'Bearer m_ck', user_agent: 'My Agent', x_special: 'special' }
    end

    describe 'body_match?' do
      let(:stubs) do
        described_class::Stubs.new do |stubs|
          stubs.post('/no_check') { [200, {}, 'ok'] }
          stubs.post('/with_string', 'abc') { [200, {}, 'ok'] }
          stubs.post('/with_hash', { name: 'Wakamoto', tags: [1, 2] }) { [200, {}, 'ok'] }
          stubs.post(
            '/with_proc',
            ->(request_body) { JSON.parse(request_body, symbolize_names: true) == { x: '!', a: [{ m: [{ a: true }], n: 123 }] } },
            { content_type: 'application/json' }
          ) do
            [200, {}, 'ok']
          end
        end
      end

      context 'when trying without any args for body' do
        subject(:without_body) { connection.post('/no_check') }

        it { expect(without_body.status).to eq 200 }
      end

      context 'when trying with string body stubs' do
        subject(:with_string) { connection.post('/with_string', 'abc') }

        it { expect(with_string.status).to eq 200 }
      end

      context 'when trying with proc body stubs' do
        subject(:with_proc) do
          connection.post('/with_proc', JSON.dump(a: [{ n: 123, m: [{ a: true }] }], x: '!'), { 'Content-Type' => 'application/json' })
        end

        it { expect(with_proc.status).to eq 200 }
      end

      context 'when trying with hash body stubs and an equal hash body' do
        subject(:with_hash) { connection.post('/with_hash', { name: 'Wakamoto', tags: [1, 2] }) }

        it { expect(with_hash.status).to eq 200 }
      end

      context 'when trying with hash body stubs and an equal JSON body' do
        subject(:with_hash) { connection.post('/with_hash', '{"tags":[1,2],"name":"Wakamoto"}') }

        it { expect(with_hash.status).to eq 200 }
      end

      context 'when trying with hash body stubs and a different JSON body' do
        subject(:with_hash) { connection.post('/with_hash', '{"name":"Wakamoto","tags":[2,1]}') }

        it { expect { with_hash }.to raise_error described_class::Stubs::NotFound }
      end

      context 'when trying with hash body stubs and a body that is not JSON' do
        subject(:with_hash) { connection.post('/with_hash', 'name=Wakamoto') }

        it { expect { with_hash }.to raise_error described_class::Stubs::NotFound }
      end
    end

    describe 'with the JSON request middleware' do
      let(:stubs) do
        described_class::Stubs.new(strict_mode: true) do |stubs|
          stubs.post('/api/push', {}, 'Content-Type': 'application/json') { [200, {}, 'ok'] }
        end
      end

      let(:connection) do
        Faraday.new do |builder|
          builder.request :json
          builder.adapter :test, stubs
        end
      end

      it 'matches a hash body stub and a symbol header stub' do
        response = connection.post('/api/push') { |req| req.body = {} }

        expect(response.status).to eq 200
        expect { stubs.verify_stubbed_calls }.not_to raise_error
      end
    end
  end

  describe 'request timeout' do
    subject(:request) do
      connection.get('/sleep') do |req|
        req.options.timeout = timeout
      end
    end

    before do
      stubs.get('/sleep') do
        sleep(0.01)
        [200, {}, '']
      end
    end

    context 'when request is within timeout' do
      let(:timeout) { 1 }

      it { expect(request.status).to eq 200 }
    end

    context 'when request is too slow' do
      let(:timeout) { 0.001 }

      it 'raises an exception' do
        expect { request }.to raise_error(Faraday::TimeoutError)
      end
    end
  end

  describe '#clear' do
    it 'removes pending stubs' do
      stubs.clear
      expect { connection.get('/hello') }.to raise_error(described_class::Stubs::NotFound)
    end

    it 'removes already consumed stubs' do
      expect(connection.get('/hello').body).to eq('hello')
      stubs.clear
      expect { connection.get('/hello') }.to raise_error(described_class::Stubs::NotFound)
    end

    it 'leaves the stubs empty' do
      stubs.clear
      expect(stubs).to be_empty
    end
  end

  describe 'Stub' do
    let(:stub_class) { described_class::Stub }
    let(:block) { proc { [200, {}, 'ok'] } }
    let(:headers) { Faraday::Utils::Headers.new('A' => 'b') }

    def build(**attributes)
      attributes = { host: 'example.test', path: '/a', query: 'x=1', headers: headers, body: 'body',
                     strict_mode: false, block: block }.merge(attributes)
      stub_class.new(*attributes.values_at(:host, :path, :query, :headers, :body, :strict_mode, :block))
    end

    it 'takes the seven attributes as positional arguments' do
      stub = build

      expect(stub.host).to eq('example.test')
      expect(stub.path).to eq('/a')
      expect(stub.query).to eq('x=1')
      expect(stub.headers).to equal(headers)
      expect(stub.body).to eq('body')
      expect(stub.strict_mode).to eq(false)
      expect(stub.block).to equal(block)
    end

    it 'takes between zero and seven positional arguments, the missing ones are nil' do
      expect(stub_class.new.to_s).to eq(' ')
      stub = stub_class.new('example.test', '/a')

      expect([stub.host, stub.path, stub.query, stub.headers, stub.body, stub.strict_mode, stub.block])
        .to eq(['example.test', '/a', nil, nil, nil, nil, nil])
      expect { stub_class.new(1, 2, 3, 4, 5, 6, 7, 8) }.to raise_error(ArgumentError)
    end

    it 'writes every attribute' do
      stub = build
      other = proc {}
      stub.host = 'other.test'
      stub.path = '/b'
      stub.query = 'y=2'
      stub.headers = {}
      stub.body = nil
      stub.strict_mode = true
      stub.block = other

      expect([stub.host, stub.path, stub.query, stub.headers, stub.body, stub.strict_mode, stub.block])
        .to eq(['other.test', '/b', 'y=2', {}, nil, true, other])
    end

    it 'is built by the stub methods with the attributes of the stub', :no_rbs_test do
      stubs = described_class::Stubs.new(strict_mode: true)
      stubs.post('http://example.test/a?x=1', 'body', 'A' => 'b', &block)
      stub, = stubs.match(Faraday::Env.from(method: :post, url: URI('http://example.test/a?x=1'),
                                            request_headers: { 'A' => 'b', 'User-Agent' => Faraday::Connection::USER_AGENT },
                                            body: 'body', params: { 'x' => '1' },
                                            request: { params_encoder: Faraday::NestedParamsEncoder }))

      expect(stub).to be_a(stub_class)
      expect([stub.host, stub.path, stub.query, stub.body, stub.strict_mode]).to eq(['example.test', '/a', 'x=1', 'body', true])
      expect(stub.headers).to be_a(Faraday::Utils::Headers)
      expect(stub.headers['a']).to eq('b')
      expect(stub.block).to equal(block)
    end

    it 'describes itself with its path and body' do
      expect(build.to_s).to eq('/a body')
      expect(build(body: nil).to_s).to eq('/a ')
    end

    describe 'value equality' do
      it 'is equal when every attribute is equal' do
        expect(build).to eq(build)
        expect(build).to eql(build)
        expect(build.hash).to eq(build.hash)
      end

      it 'is not equal when an attribute differs' do
        expect(build).not_to eq(build(path: '/b'))
        expect(build).not_to eql(build(path: '/b'))
        expect(build).not_to eq(build(block: proc {}))
        expect(build).not_to eq(build(strict_mode: true))
      end

      it 'is not equal to another class' do
        expect(build).not_to eq(nil)
        expect(build).not_to eq('/a body')
      end

      it 'makes a request consume every stub that is equal to the matching one', :no_rbs_test do
        stubs = described_class::Stubs.new
        stubs.get('/a', &block)
        stubs.get('/a', &block)
        connection = Faraday.new { |builder| builder.adapter :test, stubs }

        connection.get('/a')

        expect { stubs.verify_stubbed_calls }.not_to raise_error
      end

      it 'keeps a stub with another block for the next request' do
        stubs = described_class::Stubs.new
        stubs.get('/a', &block)
        stubs.get('/a') { [201, {}, 'second'] }
        connection = Faraday.new { |builder| builder.adapter :test, stubs }

        expect(connection.get('/a').status).to eq(200)
        expect { stubs.verify_stubbed_calls }.to raise_error(RuntimeError, %r{Expected get /a})
        expect(connection.get('/a').status).to eq(201)
        expect { stubs.verify_stubbed_calls }.not_to raise_error
      end
    end
  end
end
