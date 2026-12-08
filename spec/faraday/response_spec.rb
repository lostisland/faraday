# frozen_string_literal: true

RSpec.describe Faraday::Response do
  subject { Faraday::Response.new(env) }

  let(:env) do
    Faraday::Env.from(status: 404, body: 'yikes', url: Faraday::Utils.URI('https://lostisland.github.io/faraday'),
                      response_headers: { 'Content-Type' => 'text/plain' })
  end

  it { expect(subject.finished?).to be_truthy }
  it { expect { subject.finish({}) }.to raise_error(RuntimeError) }
  it { expect(subject.success?).to be_falsey }
  it { expect(subject.status).to eq(404) }
  it { expect(subject.body).to eq('yikes') }
  it { expect(subject.url).to eq(URI('https://lostisland.github.io/faraday')) }
  it { expect(subject.headers['Content-Type']).to eq('text/plain') }
  it { expect(subject.headers[:content_type]).to eq('text/plain') }
  it { expect(subject['content-type']).to eq('text/plain') }

  describe '#headers' do
    it { expect(subject.headers).to be_a(Faraday::Utils::Headers) }

    context 'when response is not finished' do
      subject { Faraday::Response.new.headers }

      it { is_expected.to be_a(Faraday::Utils::Headers) }
      it { is_expected.to be_empty }
      it { is_expected.not_to be_frozen }
    end
  end

  describe '#body' do
    context 'when a nil-status response has distinct request and response bodies' do
      let(:env) { Faraday::Env.from(status: nil, request_body: 'request', response_body: 'response') }

      it { expect(subject.body).to eq('response') }
    end

    context 'when the explicit response body is false' do
      let(:env) { Faraday::Env.from(status: nil, request_body: 'request', response_body: false) }

      it { expect(subject.body).to be(false) }
    end

    context 'when a nil-status response only has the legacy Env body' do
      let(:env) { Faraday::Env.from(status: nil, body: 'legacy-body') }

      it { expect(subject.body).to eq('legacy-body') }
    end
  end

  describe '#apply_request' do
    before { subject.apply_request(body: 'a=b', method: :post) }

    it { expect(subject.body).to eq('yikes') }
    it { expect(subject.env[:method]).to eq(:post) }
  end

  describe '#to_hash' do
    let(:hash) { subject.to_hash }

    it { expect(hash).to be_a(Hash) }
    it { expect(hash[:status]).to eq(subject.status) }
    it { expect(hash[:response_headers]).to eq(subject.headers) }
    it { expect(hash[:body]).to eq(subject.body) }
    it { expect(hash[:url]).to eq(subject.env.url) }

    context 'when response is not finished' do
      subject { Faraday::Response.new.to_hash }

      it { is_expected.to eq({ status: nil, body: nil, response_headers: {}, url: nil }) }
    end
  end

  describe 'marshal serialization support' do
    subject { Faraday::Response.new }
    let(:loaded) { Marshal.load(Marshal.dump(subject)) }

    before do
      subject.on_complete {}
      subject.finish(env.merge(params: 'moo'))
    end

    it { expect(loaded.env[:params]).to be_nil }
    it { expect(loaded.env[:body]).to eq(env[:body]) }
    it { expect(loaded.env[:response_headers]).to eq(env[:response_headers]) }
    it { expect(loaded.env[:status]).to eq(env[:status]) }
    it { expect(loaded.env[:url]).to eq(env[:url]) }

    context 'when the response is not finished' do
      let(:loaded) { Marshal.load(Marshal.dump(Faraday::Response.new)) }

      it { expect(loaded).not_to be_finished }
      it { expect(loaded.env).to be_nil }

      it 'can still register callbacks and be finished' do
        called = false
        loaded.on_complete { called = true }
        loaded.finish(env)

        expect(called).to be(true)
        expect(loaded.status).to eq(404)
      end
    end
  end

  describe '#finish' do
    subject { Faraday::Response.new }

    it 'releases callbacks once they have been called' do
      subject.on_complete {}
      expect(subject.instance_variable_get(:@on_complete_callbacks).size).to eq(1)

      subject.finish(env)

      expect(subject.instance_variable_get(:@on_complete_callbacks)).to be_empty
    end

    it 'calls every callback with the finished env' do
      received = []
      subject.on_complete { |e| received << [:first, e] }
      subject.on_complete { |e| received << [:second, e] }

      subject.finish(env)

      expect(received).to eq([[:first, subject.env], [:second, subject.env]])
    end
  end

  describe '#on_complete' do
    subject { Faraday::Response.new }

    it 'parse body on finish' do
      subject.on_complete { |env| env[:body] = env[:body].upcase }
      subject.finish(env)

      expect(subject.body).to eq('YIKES')
    end

    it 'can access response body in on_complete callback' do
      subject.on_complete { |env| env[:body] = subject.body.upcase }
      subject.finish(env)

      expect(subject.body).to eq('YIKES')
    end

    it 'can access response body in on_complete callback' do
      callback_env = nil
      subject.on_complete { |env| callback_env = env }
      subject.finish({})

      expect(subject.env).to eq(callback_env)
    end
  end
end
