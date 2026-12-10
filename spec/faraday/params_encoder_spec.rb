# frozen_string_literal: true

RSpec.describe Faraday::ParamsEncoder do
  it 'is extended by the encoders of Faraday, after their own methods' do
    expect(Faraday::NestedParamsEncoder).to be_a(described_class)
    expect(Faraday::FlatParamsEncoder).to be_a(described_class)
    expect(Faraday::NestedParamsEncoder.method(:encode).owner).to eq(Faraday::EncodeMethods)
    expect(Faraday::NestedParamsEncoder.method(:decode).owner).to eq(Faraday::DecodeMethods)
    expect(Faraday::FlatParamsEncoder.method(:encode).owner).to eq(Faraday::FlatParamsEncoder.singleton_class)
    expect(Faraday::FlatParamsEncoder.method(:decode).owner).to eq(Faraday::FlatParamsEncoder.singleton_class)
  end

  it 'forwards to the methods of a module extended before it' do
    implementation = Module.new do
      def encode(params)
        params.inspect
      end

      def decode(query)
        { 'query' => query }
      end
    end
    encoder = Module.new
    encoder.extend(implementation)
    encoder.extend(described_class)

    expect(encoder.encode(a: 1)).to eq({ a: 1 }.inspect)
    expect(encoder.decode('a=1')).to eq('query' => 'a=1')
  end

  it 'has no encode and decode of its own' do
    encoder = Module.new.extend(described_class)

    expect { encoder.encode(a: 1) }.to raise_error(NoMethodError, /super: no superclass method/)
    expect { encoder.decode('a=1') }.to raise_error(NoMethodError, /super: no superclass method/)
  end

  it 'is not required from a params encoder' do
    duck = Class.new do
      def encode(params)
        params.map { |key, value| "#{key}:#{value}" }.join(';')
      end

      def decode(query)
        query.to_s.split(';').to_h { |pair| pair.split(':') }
      end
    end.new
    conn = Faraday.new('http://example.com', request: { params_encoder: duck }) do |f|
      f.adapter(:test) { |stub| stub.get('/?a:1') { |env| [200, {}, env.params.inspect] } }
    end

    expect(duck).not_to be_a(described_class)
    expect(conn.options.params_encoder).to be(duck)
    expect(conn.build_url('/', a: 1).query).to eq('a:1')
    expect(conn.get('/', a: 1).body).to eq({ 'a' => '1' }.inspect)
  end
end
