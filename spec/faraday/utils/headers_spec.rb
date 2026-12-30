# frozen_string_literal: true

RSpec.describe Faraday::Utils::Headers do
  subject { Faraday::Utils::Headers.new }

  context 'when Content-Type is set to application/json' do
    before { subject['Content-Type'] = 'application/json' }

    it { expect(subject.keys).to eq(['Content-Type']) }
    it { expect(subject['Content-Type']).to eq('application/json') }
    it { expect(subject['CONTENT-TYPE']).to eq('application/json') }
    it { expect(subject['content-type']).to eq('application/json') }
    it { is_expected.to include('content-type') }
  end

  context 'when Content-Type is set to application/xml' do
    before { subject['Content-Type'] = 'application/xml' }

    it { expect(subject.keys).to eq(['Content-Type']) }
    it { expect(subject['Content-Type']).to eq('application/xml') }
    it { expect(subject['CONTENT-TYPE']).to eq('application/xml') }
    it { expect(subject['content-type']).to eq('application/xml') }
    it { is_expected.to include('content-type') }
  end

  describe 'looking up a header with a symbol' do
    subject(:headers) { described_class.new('Content-Type' => 'application/json', 'X-Nil' => nil) }

    it 'finds it like #[] and #fetch do' do
      expect(headers[:content_type]).to eq('application/json')
      expect(headers.fetch(:content_type)).to eq('application/json')
      expect(headers).to include(:content_type)
    end

    it 'finds it with each alias of #include?' do
      expect(headers.key?(:content_type)).to be(true)
      expect(headers.member?(:content_type)).to be(true)
      expect(headers.has_key?(:content_type)).to be(true) # rubocop:disable Style/PreferredHashMethods
    end

    it 'finds a header whose value is nil' do
      expect(headers.key?(:x_nil)).to be(true)
    end

    it 'does not find a header that is not set' do
      expect(headers.key?(:x_missing)).to be(false)
    end

    it 'does not raise for a key that is neither a string nor a symbol' do
      expect(headers.key?(1)).to be(false)
    end
  end

  describe 'looking up several headers at once' do
    subject(:headers) { described_class.new('Content-Type' => 'application/json', 'X-Id' => '1', 'X-Nil' => nil) }

    it '#values_at ignores case and accepts symbols' do
      expect(headers.values_at('content-type', :x_id, 'x-missing')).to eq(['application/json', '1', nil])
    end

    it '#fetch_values ignores case and accepts symbols' do
      expect(headers.fetch_values('content-type', :x_id, 'X-NIL')).to eq(['application/json', '1', nil])
    end

    it '#fetch_values raises for a header that is not set' do
      expect { headers.fetch_values('content-type', :x_missing) }
        .to raise_error(KeyError) { |error| expect(error.key).to eq('X-Missing') }
    end

    it '#fetch_values calls the block for a header that is not set' do
      expect(headers.fetch_values('content-type', :x_missing) { |key| key }).to eq(['application/json', 'X-Missing'])
    end

    it '#slice ignores case, accepts symbols and keeps the stored names' do
      expect(headers.slice('content-type', :x_id, 'x-missing'))
        .to eq('Content-Type' => 'application/json', 'X-Id' => '1')
    end

    it '#except ignores case and accepts symbols' do
      expect(headers.except('content-type', :x_id, 'x-missing')).to eq('X-Nil' => nil)
    end

    it '#assoc ignores case, accepts symbols and returns the stored name' do
      expect(headers.assoc('content-type')).to eq(['Content-Type', 'application/json'])
      expect(headers.assoc(:x_id)).to eq(%w[X-Id 1])
      expect(headers.assoc('x-missing')).to be_nil
    end

    it 'does not modify the headers' do
      expect { headers.except('content-type') }.not_to(change { headers.to_hash })
    end
  end

  describe 'Hash mutators keeping the name index in sync' do
    subject(:headers) { described_class.new('X-Keep' => '1', 'X-Drop' => '2', 'X-Nil' => nil) }

    def expect_dropped(name)
      expect(headers).not_to include(name)
      expect(headers[name]).to be_nil
      expect(headers['x-keep']).to eq('1')
    end

    it '#store returns what #[]= returns' do
      expect(headers.store(:x_list, %w[a b])).to eq('a, b')
      expect(headers.method(:[]=).call(:x_list, %w[a b])).to eq('a, b')
    end

    it '#update merges like #merge! and returns the headers' do
      expect(headers.update(x_new: 'v')).to equal(headers)
      expect(headers['X-New']).to eq('v')
    end

    it '#store behaves like #[]=' do
      headers.store(:x_new, 'v')

      expect(headers['X-New']).to eq('v')
      expect(headers['x-new']).to eq('v')
    end

    it '#clear forgets every name' do
      headers.clear

      expect(headers).to be_empty
      expect(headers).not_to include('x-keep')
      headers['x-keep'] = 'again'
      expect(headers.keys).to eq(['x-keep'])
    end

    it '#shift forgets the removed name' do
      removed, = headers.shift

      expect(headers).not_to include(removed)
      expect(headers[removed]).to be_nil
    end

    it '#compact! forgets names whose value was removed' do
      headers.compact!

      expect(headers).not_to include('x-nil')
      expect(headers['x-keep']).to eq('1')
    end

    it '#delete_if forgets deleted names' do
      headers.delete_if { |key, _| key == 'X-Drop' }
      expect_dropped('x-drop')
    end

    it '#reject! forgets rejected names' do
      headers.reject! { |key, _| key == 'X-Drop' }
      expect_dropped('x-drop')
    end

    it '#keep_if forgets names that were not kept' do
      headers.keep_if { |key, _| key == 'X-Keep' }

      expect(headers.keys).to eq(['X-Keep'])
      expect(headers).not_to include('x-drop')
    end

    it '#select! and #filter! forget names that were not selected' do
      headers.select! { |key, _| key == 'X-Keep' }
      expect(headers).not_to include('x-drop')

      headers['X-Other'] = '3'
      headers.filter! { |key, _| key == 'X-Keep' }
      expect(headers).not_to include('x-other')
    end

    it '#transform_keys! with a block re-indexes the new names' do
      headers.transform_keys!(&:downcase)

      expect(headers.keys).to eq(%w[x-keep x-drop x-nil])
      expect(headers['X-KEEP']).to eq('1')
    end

    it '#transform_keys! with a mapping re-indexes the new names' do
      headers.transform_keys!('X-Drop' => 'Y-Renamed')

      expect(headers['y-renamed']).to eq('2')
      expect(headers).not_to include('x-drop')
    end

    it '#rehash keeps lookups working' do
      expect { headers.rehash }.not_to(change { headers['x-keep'] })
    end

    %i[delete_if reject!].each do |method|
      it "##{method} keeps the index in sync when the block raises" do
        expect do
          headers.public_send(method) { |key, _| key == 'X-Drop' ? raise('boom') : key == 'X-Keep' }
        end.to raise_error('boom')

        # X-Keep was already removed before the block raised on X-Drop.
        expect(headers.keys).to eq(%w[X-Drop X-Nil])
        expect(headers).not_to include('x-keep')
        expect(headers['x-drop']).to eq('2')
      end

      it "##{method} keeps the index in sync when the block breaks out" do
        headers.public_send(method) do |key, _|
          break if key == 'X-Drop'

          true
        end

        expect(headers.keys).to eq(%w[X-Drop X-Nil])
        expect(headers).not_to include('x-keep')
        expect(headers['x-drop']).to eq('2')
      end
    end

    describe 'avoiding a redundant index rebuild' do
      def expect_rebuilds(count)
        expect(headers).to receive(:rebuild_names).exactly(count).times.and_call_original
        yield
      end

      %i[delete_if keep_if reject! select! filter!].each do |method|
        it "##{method} does not rebuild when called without a block" do
          expect_rebuilds(0) { headers.public_send(method) }
        end

        it "##{method} rebuilds once when called with a block" do
          expect_rebuilds(1) { headers.public_send(method) { true } }
        end

        it "##{method} rebuilds once in total when its enumerator is iterated" do
          expect_rebuilds(1) { headers.public_send(method).each { |key| key == 'X-Keep' } }
        end
      end

      it '#transform_keys! does not rebuild when called without a block or mapping' do
        expect_rebuilds(0) { headers.transform_keys! }
      end

      it '#transform_keys! rebuilds once when iterating its enumerator' do
        expect_rebuilds(1) { headers.transform_keys!.each(&:downcase) }
      end

      it '#transform_keys! rebuilds once when given a mapping' do
        expect_rebuilds(1) { headers.transform_keys!('X-Drop' => 'Y-Renamed') }
      end

      it '#transform_keys! rebuilds once when given a block' do
        expect_rebuilds(1) { headers.transform_keys!(&:downcase) }
      end

      %i[shift compact! rehash].each do |method|
        it "##{method} rebuilds once" do
          expect_rebuilds(1) { headers.public_send(method) }
        end
      end
    end
  end

  describe 'header name normalization' do
    let(:key_map) { described_class::KeyMap }
    let(:string_name) { 'X-Faraday-Spec-Uncached' }
    let(:symbol_name) { :x_faraday_spec_cached }

    around do |example|
      key_map.delete(string_name)
      key_map.delete(symbol_name)
      example.run
    ensure
      key_map.delete(string_name)
      key_map.delete(symbol_name)
    end

    it 'preserves the original casing of string header names' do
      headers = described_class.new(string_name => 'value')

      expect(headers.keys).to eq([string_name])
      expect(headers['x-faraday-spec-uncached']).to eq('value')
    end

    it 'does not retain string header names in the global KeyMap' do
      headers = described_class.new
      headers[string_name] = 'value'

      expect(key_map).not_to have_key(string_name)
    end

    it 'converts symbol header names' do
      headers = described_class.new
      headers[symbol_name] = 'value'

      expect(headers.keys).to eq(['X-Faraday-Spec-Cached'])
    end

    it 'keeps using the special-cased names' do
      headers = described_class.new
      headers[:etag] = 'abc'

      expect(headers.keys).to eq(['ETag'])
    end
  end

  describe '#equivalent?' do
    subject(:headers) { described_class.new('Content-Type' => 'application/json', 'X-Id' => 'a') }

    it { is_expected.to be_equivalent('content-type' => 'application/json', 'x-id' => 'a') }
    it { is_expected.to be_equivalent(described_class.new('CONTENT-TYPE' => 'application/json', 'X-ID' => 'a')) }
    it { is_expected.to be_equivalent('Content-Type': 'application/json', x_id: 'a') }
    it { is_expected.not_to be_equivalent('Content-Type' => 'Application/JSON', 'X-Id' => 'a') }
    it { is_expected.not_to be_equivalent('Content-Type' => 'application/json') }
    it { is_expected.not_to be_equivalent('Content-Type' => 'application/json', 'X-Id' => 'a', 'X-Other' => 'b') }
  end

  describe '#fetch' do
    before { subject['Content-Type'] = 'application/json' }

    it { expect(subject.fetch('Content-Type')).to eq('application/json') }
    it { expect(subject.fetch('CONTENT-TYPE')).to eq('application/json') }
    it { expect(subject.fetch(:content_type)).to eq('application/json') }
    it { expect(subject.fetch('invalid', 'default')).to eq('default') }
    it { expect(subject.fetch('invalid', false)).to eq(false) }
    it { expect(subject.fetch('invalid', nil)).to be_nil }
    it { expect(subject.fetch('Invalid') { |key| "#{key} key" }).to eq('Invalid key') }
    it 'calls a block when provided' do
      block_called = false
      expect(subject.fetch('content-type') { block_called = true }).to eq('application/json')
      expect(block_called).to be_falsey
    end
    it 'raises an error if key not found' do
      expected_error = defined?(KeyError) ? KeyError : IndexError
      expect { subject.fetch('invalid') }.to raise_error(expected_error)
    end
  end

  describe '#delete' do
    before do
      subject['Content-Type'] = 'application/json'
      @deleted = subject.delete('content-type')
    end

    it { expect(@deleted).to eq('application/json') }
    it { expect(subject.size).to eq(0) }
    it { is_expected.not_to include('content-type') }
    it { expect(subject.delete('content-type')).to be_nil }

    it 'calls the block with the header name when the header is not set' do
      expect(subject.delete(:x_missing) { |key| "no #{key}" }).to eq('no X-Missing')
    end

    it 'does not call the block when the header is set' do
      subject['X-Id'] = '1'
      expect(subject.delete('x-id') { 'default' }).to eq('1')
    end

    it 'does not raise on frozen headers when the header is not set' do
      expect(subject.freeze.delete('X-Missing')).to be_nil
    end
  end

  describe '.[]' do
    subject(:headers) { described_class[{ 'Content-Type' => 'application/json', x_id: '1' }] }

    it 'builds headers that ignore case and accept symbols' do
      expect(headers['content-type']).to eq('application/json')
      expect(headers).to include(:content_type)
      expect(headers.keys).to eq(%w[Content-Type X-Id])
    end

    it 'keeps the name index in sync when a header is replaced' do
      headers['content-type'] = 'text/html'
      expect(headers).to eq('Content-Type' => 'text/html', 'X-Id' => '1')
    end

    it 'joins array values with a comma, like .new' do
      expect(described_class['Accept' => %w[text/html text/plain]]).to eq('Accept' => 'text/html, text/plain')
    end
  end

  describe '#dig' do
    before { subject['Content-Type'] = 'application/json' }

    it { expect(subject&.dig('Content-Type')).to eq('application/json') }
    it { expect(subject&.dig('CONTENT-TYPE')).to eq('application/json') }
    it { expect(subject&.dig(:content_type)).to eq('application/json') }
    it { expect(subject&.dig('invalid')).to be_nil }
  end

  describe '#parse' do
    context 'when response headers leave http status line out' do
      let(:headers) { "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\n\r\n" }

      before { subject.parse(headers) }

      it { expect(subject.keys).to eq(%w[Content-Type]) }
      it { expect(subject['Content-Type']).to eq('text/html') }
      it { expect(subject['content-type']).to eq('text/html') }
    end

    context 'when response headers values include a colon' do
      let(:headers) { "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nLocation: http://httpbingo.org/\r\n\r\n" }

      before { subject.parse(headers) }

      it { expect(subject['location']).to eq('http://httpbingo.org/') }
    end

    context 'when response headers include a blank line' do
      let(:headers) { "HTTP/1.1 200 OK\r\n\r\nContent-Type: text/html\r\n\r\n" }

      before { subject.parse(headers) }

      it { expect(subject['content-type']).to eq('text/html') }
    end

    context 'when response headers include already stored keys' do
      let(:headers) { "HTTP/1.1 200 OK\r\nX-Numbers: 123\r\n\r\n" }

      before do
        h = subject
        h[:x_numbers] = 8
        h.parse(headers)
      end

      it do
        expect(subject[:x_numbers]).to eq('8, 123')
      end
    end

    context 'when an already stored value is a frozen string' do
      let(:stored) { '8'.freeze } # rubocop:disable Style/RedundantFreeze

      before do
        subject['X-Numbers'] = stored
        subject.parse("HTTP/1.1 200 OK\r\nX-Numbers: 123\r\n\r\n")
      end

      it { expect(subject['x-numbers']).to eq('8, 123') }
      it { expect(stored).to eq('8') }
    end

    context 'when an already stored value is a mutable string' do
      let(:stored) { +'8' }

      before do
        subject['X-Numbers'] = stored
        subject.parse("HTTP/1.1 200 OK\r\nX-Numbers: 123\r\n\r\n")
      end

      it { expect(subject['x-numbers']).to eq('8, 123') }
      it { expect(stored).to eq('8') }
    end

    context 'when a repeated header has no colon' do
      it 'keeps the stored value' do
        subject.parse("HTTP/1.1 200 OK\r\nX-Numbers: 8\r\nX-Numbers\r\n\r\n")
        expect(subject['x-numbers']).to eq('8')
      end

      it 'uses the value that comes after it' do
        subject.parse("HTTP/1.1 200 OK\r\nX-Numbers\r\nX-Numbers: 8\r\n\r\n")
        expect(subject['x-numbers']).to eq('8')
      end
    end

    context 'when a repeated header has an empty value' do
      it 'keeps the stored value' do
        subject.parse("HTTP/1.1 200 OK\r\nX-Numbers: 8\r\nX-Numbers:\r\n\r\n")
        expect(subject['x-numbers']).to eq('8')
      end

      it 'uses the value that comes after it' do
        subject.parse("HTTP/1.1 200 OK\r\nX-Numbers:\r\nX-Numbers: 8\r\n\r\n")
        expect(subject['x-numbers']).to eq('8')
      end

      it 'skips it between other values' do
        subject.parse("HTTP/1.1 200 OK\r\nX-Numbers: 8\r\nX-Numbers:\r\nX-Numbers: 123\r\n\r\n")
        expect(subject['x-numbers']).to eq('8, 123')
      end

      it 'stays empty when all the values are empty' do
        subject.parse("HTTP/1.1 200 OK\r\nX-Numbers:\r\nX-Numbers:\r\n\r\n")
        expect(subject['x-numbers']).to eq('')
      end
    end

    context 'when response headers contain tabs, non-ASCII values, or multiple status lines' do
      it 'keeps only the last response block and strips leading OWS' do
        subject.parse(
          "HTTP/1.1 100 Continue\r\nX-Temp: 1\r\n\r\n" \
          "HTTP/1.1 200 OK\r\nX-Tab:\t  hello\r\nX-Utf8:  café\r\n\r\n"
        )
        expect(subject['x-temp']).to be_nil
        expect(subject['x-tab']).to eq('hello')
        expect(subject['x-utf8']).to eq('café')
      end

      it 'ignores a lone status line with no headers' do
        subject.parse('HTTP/1.1 200 OK')
        expect(subject).to be_empty
      end
    end
  end
end
