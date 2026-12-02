# frozen_string_literal: true

RSpec.describe Faraday::OptionsLike do
  # `Faraday::Options.new(:legacy)` is an anonymous Struct subclass, as third-party
  # code makes them: it must get `to_hash` and `deep_dup` from `Options`.
  let(:includers) do
    [Faraday::Options, Faraday::BaseOptions, Faraday::Env, Faraday::ConnectionOptions,
     Faraday::RequestOptions, Faraday::SSLOptions, Faraday::ProxyOptions, Faraday::Options.new(:legacy)]
  end

  %i[to_hash deep_dup].each do |name|
    describe "##{name}" do
      it 'is implemented by every class that includes the module, before the module itself' do
        includers.each do |klass|
          owner = klass.instance_method(name).owner

          expect(owner).not_to be(described_class), "#{klass} gets ##{name} from OptionsLike"
          expect(klass.ancestors.index(owner)).to be < klass.ancestors.index(described_class)
        end
      end

      it 'raises NoMethodError in a class that includes the module without implementing it' do
        bare = Class.new { include Faraday::OptionsLike }

        expect { bare.new.public_send(name) }.to raise_error(NoMethodError)
      end

      it 'does not take the place of the implementation of a superclass' do
        parent = Class.new { define_method(name) { :from_parent } }
        child = Class.new(parent) { include Faraday::OptionsLike }

        expect(child.new.public_send(name)).to eq(:from_parent)
      end
    end
  end
end
