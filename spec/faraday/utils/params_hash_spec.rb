# frozen_string_literal: true

RSpec.describe Faraday::Utils::ParamsHash do
  subject(:params) { described_class.new }

  before { params[:page] = 2 }

  it 'stores keys as strings' do
    expect(params.keys).to eq(['page'])
  end

  describe 'looking up a key with a symbol' do
    it 'finds it like #[] and #include? do' do
      expect(params[:page]).to eq(2)
      expect(params).to include(:page)
      expect(params.key?(:page)).to be(true)
    end

    it 'finds it with #fetch' do
      expect(params.fetch(:page)).to eq(2)
    end

    it 'uses the #fetch default for a missing key' do
      expect(params.fetch(:missing, 1)).to eq(1)
    end

    it 'passes the string key to the #fetch block for a missing key' do
      expect(params.fetch(:missing) { |key| key }).to eq('missing')
    end

    it 'raises KeyError with the string key from #fetch for a missing key' do
      expect { params.fetch(:missing) }.to raise_error(KeyError) { |error| expect(error.key).to eq('missing') }
    end

    it 'finds it with #dig' do
      params[:filter] = { 'name' => 'nigiri' }
      expect(params.dig(:filter, 'name')).to eq('nigiri')
    end

    it 'finds it with #values_at and #fetch_values' do
      params[:per_page] = 10
      expect(params.values_at(:page, :per_page, :missing)).to eq([2, 10, nil])
      expect(params.fetch_values(:page, :per_page)).to eq([2, 10])
    end

    it 'finds it with #slice' do
      params[:per_page] = 10
      expect(params.slice(:page, :missing)).to eq('page' => 2)
    end

    it 'finds it with #except' do
      params[:per_page] = 10
      expect(params.except(:page)).to eq('per_page' => 10)
    end
  end

  describe '.[]' do
    it 'converts the keys of a hash' do
      params = described_class[{ page: 2, 'per_page' => 10 }]
      expect(params).to be_a(described_class)
      expect(params.keys).to eq(%w[page per_page])
      expect(params.fetch(:page)).to eq(2)
    end

    it 'converts the keys of key-value pairs' do
      expect(described_class[[[:page, 2]]].keys).to eq(['page'])
    end
  end

  describe '#store' do
    it 'converts the key like #[]=' do
      params.store(:per_page, 10)
      expect(params.keys).to eq(%w[page per_page])
      expect(params['per_page']).to eq(10)
    end
  end

  describe '#merge, #merge! and #update with a block' do
    it 'calls the block for a conflicting key, like Hash' do
      expect(params.merge(page: 3) { |_key, old, _new| old }).to eq('page' => 2)
      expect(params.update(page: 3) { |_key, _old, new| new + 1 }).to eq('page' => 4)
      expect(params.merge!(page: 5) { |_key, old, _new| old }).to eq('page' => 4)
    end

    it 'passes the string key to the block and accepts several hashes' do
      merged = params.merge({ per_page: 10 }, { page: 3 }) { |key, _old, _new| key }

      expect(merged).to eq('page' => 'page', 'per_page' => 10)
    end
  end
end
