# frozen_string_literal: true

RSpec.describe Faraday::Request::Instrumentation do
  class FakeInstrumenter
    attr_reader :instrumentations

    def initialize
      @instrumentations = []
    end

    def instrument(name, env)
      @instrumentations << [name, env]
      yield
    end
  end

  let(:config) { {} }
  let(:options) { Faraday::Request::Instrumentation::Options.from config }
  let(:instrumenter) { FakeInstrumenter.new }
  let(:conn) do
    Faraday.new do |f|
      f.request :instrumentation, config.merge(instrumenter: instrumenter)
      f.adapter :test do |stub|
        stub.get '/' do
          [200, {}, 'ok']
        end
      end
    end
  end

  it { expect(options.name).to eq('request.faraday') }
  it 'defaults to ActiveSupport::Notifications' do
    res = options.instrumenter
  rescue NameError => e
    expect(e.to_s).to match('ActiveSupport')
  else
    expect(res).to eq(ActiveSupport::Notifications)
  end

  it 'instruments with default name' do
    expect(instrumenter.instrumentations.size).to eq(0)

    res = conn.get '/'
    expect(res.body).to eq('ok')
    expect(instrumenter.instrumentations.size).to eq(1)

    name, env = instrumenter.instrumentations.first
    expect(name).to eq('request.faraday')
    expect(env[:url].path).to eq('/')
  end

  context 'with custom name' do
    let(:config) { { name: 'custom' } }

    it { expect(options.name).to eq('custom') }
    it 'instruments with custom name' do
      expect(instrumenter.instrumentations.size).to eq(0)

      res = conn.get '/'
      expect(res.body).to eq('ok')
      expect(instrumenter.instrumentations.size).to eq(1)

      name, env = instrumenter.instrumentations.first
      expect(name).to eq('custom')
      expect(env[:url].path).to eq('/')
    end
  end

  context 'with custom instrumenter' do
    let(:config) { { instrumenter: :custom } }

    it { expect(options.instrumenter).to eq(:custom) }
  end

  describe 'Options' do
    let(:options_class) { described_class::Options }
    let(:notifications) { Object.new }

    before { stub_const('ActiveSupport::Notifications', notifications) }

    it 'has the two attributes of the middleware' do
      expect(options_class.members).to eq(%i[name instrumenter])
    end

    describe '.from' do
      it 'returns empty options for nil' do
        expect(options_class.from(nil).to_hash).to eq(name: 'request.faraday', instrumenter: notifications)
      end

      it 'reads a Hash with symbol keys' do
        options = options_class.from(name: 'custom', instrumenter: :custom)

        expect(options.name).to eq('custom')
        expect(options.instrumenter).to eq(:custom)
      end

      it 'reads a Hash with string keys' do
        options = options_class.from('name' => 'custom', 'instrumenter' => :custom)

        expect(options.name).to eq('custom')
        expect(options.instrumenter).to eq(:custom)
      end

      it 'copies the values of other options' do
        original = options_class.from(name: 'custom', instrumenter: :custom)
        options = options_class.from(original)

        expect(options).to be_a(options_class)
        expect(options.name).to eq('custom')
        expect(options.instrumenter).to eq(:custom)
      end

      it 'raises NoMethodError for an unknown key' do
        expect { options_class.from(unknown: 1) }.to raise_error(NoMethodError, /unknown/)
      end
    end

    describe 'the readers' do
      it 'return the defaults when nothing is set' do
        options = options_class.from(nil)

        expect(options.name).to eq('request.faraday')
        expect(options.instrumenter).to equal(notifications)
      end

      it 'return the defaults when the values are nil or false' do
        options = options_class.from(nil)
        options.name = nil
        options.instrumenter = false

        expect(options.name).to eq('request.faraday')
        expect(options.instrumenter).to equal(notifications)
      end

      it 'return the values that are set' do
        options = options_class.from(nil)
        options.name = 'custom'
        options.instrumenter = :custom

        expect(options.name).to eq('custom')
        expect(options.instrumenter).to eq(:custom)
      end

      it 'do not look up ActiveSupport::Notifications when the instrumenter is set' do
        hide_const('ActiveSupport')

        expect(options_class.from(instrumenter: :custom).instrumenter).to eq(:custom)
      end

      it 'raise NameError for the default instrumenter without ActiveSupport' do
        hide_const('ActiveSupport')

        expect { options_class.from(nil).instrumenter }.to raise_error(NameError, /ActiveSupport/)
      end
    end

    it 'converts to a Hash' do
      options = options_class.from(name: 'custom', instrumenter: :custom)

      expect(options.to_hash).to eq(name: 'custom', instrumenter: :custom)
    end

    it 'updates and merges' do
      options = options_class.from(name: 'custom', instrumenter: :custom)

      expect(options.merge(name: 'other').to_hash).to eq(name: 'other', instrumenter: :custom)
      expect(options.update(instrumenter: :other).to_hash).to eq(name: 'custom', instrumenter: :other)
    end

    it 'is an options-like object' do
      expect(options_class.from(nil)).to be_a(Faraday::OptionsLike)
    end
  end

  describe 'the middleware options' do
    let(:conn) do
      Faraday.new do |f|
        f.request :instrumentation, config
        f.adapter :test do |stub|
          stub.get('/') { [200, {}, 'ok'] }
        end
      end
    end

    before { stub_const('ActiveSupport::Notifications', instrumenter) }

    context 'without options' do
      let(:config) { nil }

      it 'instruments with the defaults' do
        conn.get('/')

        expect(instrumenter.instrumentations.map(&:first)).to eq(['request.faraday'])
      end
    end

    context 'with string keys' do
      let(:config) { { 'name' => 'custom', 'instrumenter' => instrumenter } }

      it 'instruments with the name and the instrumenter' do
        conn.get('/')

        expect(instrumenter.instrumentations.map(&:first)).to eq(['custom'])
      end
    end

    context 'with an options object' do
      let(:config) { described_class::Options.from(name: 'custom', instrumenter: instrumenter) }

      it 'instruments with the name and the instrumenter' do
        conn.get('/')

        expect(instrumenter.instrumentations.map(&:first)).to eq(['custom'])
      end
    end

    context 'with a false name' do
      let(:config) { { name: false } }

      it 'instruments with the default name' do
        conn.get('/')

        expect(instrumenter.instrumentations.map(&:first)).to eq(['request.faraday'])
      end
    end
  end
end
