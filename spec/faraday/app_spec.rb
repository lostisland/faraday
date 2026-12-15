# frozen_string_literal: true

RSpec.describe Faraday::App do
  let(:env) { Faraday::Env.new }

  it 'is included in Middleware and Adapter, after their own methods' do
    expect(Faraday::Middleware.ancestors.first(2)).to eq([Faraday::Middleware, described_class])
    expect(Faraday::Adapter.ancestors.first(2)).to eq([Faraday::Adapter, described_class])
    expect(Faraday::Middleware.instance_method(:call).owner).to eq(Faraday::Middleware)
    expect(Faraday::Adapter.instance_method(:call).owner).to eq(Faraday::Adapter)
  end

  it 'is a plain module with one method', :no_rbs_test do
    expect(described_class).to be_a(Module)
    expect(described_class.instance_methods(false)).to eq([:call])
  end

  it 'leaves the call of the including class in place' do
    app = Class.new do
      include Faraday::App

      def call(env)
        [:own, env]
      end
    end

    expect(app.new.call(env)).to eq([:own, env])
  end

  it 'forwards to the call of a superclass' do
    parent = Class.new do
      def call(env)
        [:parent, env]
      end
    end
    app = Class.new(parent) { include Faraday::App }

    expect(app.new.call(env)).to eq([:parent, env])
  end

  it 'has no call of its own' do
    app = Class.new { include Faraday::App }

    expect { app.new.call(env) }.to raise_error(NoMethodError, /super: no superclass method/)
  end

  it 'is not required from the elements of a stack' do
    duck = Class.new do
      def initialize(app)
        @app = app
      end

      def call(env)
        @app.call(env)
      end
    end
    conn = Faraday.new do |f|
      f.use duck
      f.adapter(:test) { |stub| stub.get('/') { [200, {}, 'ok'] } }
    end

    expect(conn.app).to be_a(duck)
    expect(conn.app).not_to be_a(described_class)
    expect(conn.get('/').body).to eq('ok')
  end
end
