# frozen_string_literal: true

RSpec.describe Faraday::Adapter do
  let(:adapter) { Faraday::Adapter.new }
  let(:request) { {} }

  describe '#call' do
    Faraday::METHODS_WITH_BODY.each do |http_method|
      it "clears a missing #{http_method} body without setting content length" do
        env = Faraday::Env.from(method: http_method.to_sym, request_headers: {})

        adapter.call(env)

        expect(env.request_body).to eq('')
        expect(env.request_headers['Content-Length']).to be_nil
      end
    end
  end

  describe '#connection' do
    let(:adapter_class) do
      Class.new(described_class) do
        def build_connection(env)
          [:connection, env]
        end
      end
    end
    let(:env) { Faraday::Env.new }

    it 'returns the connection that build_connection builds' do
      expect(adapter_class.new.connection(env)).to eq([:connection, env])
    end

    it 'yields the connection and returns the result of the block' do
      expect(adapter_class.new.connection(env, &:first)).to eq(:connection)
    end

    it 'calls a private build_connection' do
      adapter_class.send(:private, :build_connection)

      expect(adapter_class.new.connection(env)).to eq([:connection, env])
    end

    it 'does not call a send method that the adapter defines' do
      adapter_class.define_method(:send) { |*| raise 'the adapter send was called' }

      expect(adapter_class.new.connection(env)).to eq([:connection, env])
    end
  end

  context '#request_timeout' do
    it 'gets :read timeout' do
      expect(timeout(:read)).to eq(nil)

      request[:timeout] = 5
      request[:write_timeout] = 1

      expect(timeout(:read)).to eq(5)

      request[:read_timeout] = 2

      expect(timeout(:read)).to eq(2)
    end

    it 'gets :open timeout' do
      expect(timeout(:open)).to eq(nil)

      request[:timeout] = 5
      request[:write_timeout] = 1

      expect(timeout(:open)).to eq(5)

      request[:open_timeout] = 2

      expect(timeout(:open)).to eq(2)
    end

    it 'gets :write timeout' do
      expect(timeout(:write)).to eq(nil)

      request[:timeout] = 5
      request[:read_timeout] = 1

      expect(timeout(:write)).to eq(5)

      request[:write_timeout] = 2

      expect(timeout(:write)).to eq(2)
    end

    it 'attempts unknown timeout type' do
      expect { timeout(:unknown) }.to raise_error(ArgumentError)
    end

    def timeout(type)
      adapter.send(:request_timeout, type, request)
    end
  end
end
