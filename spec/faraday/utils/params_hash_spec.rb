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

    it 'uses the #fetch default and block for a missing key' do
      expect(params.fetch(:missing, 1)).to eq(1)
      expect(params.fetch(:missing) { |key| "no #{key}" }).to eq('no missing')
    end

    it 'raises KeyError from #fetch for a missing key' do
      expect { params.fetch(:missing) }.to raise_error(KeyError)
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
  end

  describe '#store' do
    it 'converts the key like #[]=' do
      params.store(:per_page, 10)
      expect(params.keys).to eq(%w[page per_page])
      expect(params['per_page']).to eq(10)
    end
  end
end
