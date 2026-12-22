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
  end
  describe 'repeated header values' do
    it 'returns every value from #get_all and keeps #[] joined' do
      headers = described_class.new('Set-Cookie' => ['a=1; Path=/', 'b=2; Expires=Wed, 21 Oct 2026 07:28:00 GMT'])

      expect(headers['Set-Cookie']).to eq('a=1; Path=/, b=2; Expires=Wed, 21 Oct 2026 07:28:00 GMT')
      expect(headers.get_all('Set-Cookie')).to eq(['a=1; Path=/', 'b=2; Expires=Wed, 21 Oct 2026 07:28:00 GMT'])
      expect(headers.get_all('set-cookie')).to eq(['a=1; Path=/', 'b=2; Expires=Wed, 21 Oct 2026 07:28:00 GMT'])
      expect(headers.get_all(:set_cookie)).to eq(['a=1; Path=/', 'b=2; Expires=Wed, 21 Oct 2026 07:28:00 GMT'])
    end

    it 'returns one value for a single-valued header and an empty array when missing' do
      headers = described_class.new('Content-Type' => 'application/json')

      expect(headers.get_all('content-type')).to eq(['application/json'])
      expect(headers.get_all('x-missing')).to eq([])
    end

    it 'does not let callers mutate the stored values through the returned array' do
      headers = described_class.new('X-Values' => %w[a b])

      headers.get_all('X-Values') << 'c'

      expect(headers.get_all('X-Values')).to eq(%w[a b])
    end

    it 'stores array values assigned with #[]= or via a Symbol key' do
      headers = described_class.new
      headers['X-Values'] = %w[a b]
      headers[:set_cookie] = %w[c=1 d=2]

      expect(headers['x-values']).to eq('a, b')
      expect(headers.get_all('x-values')).to eq(%w[a b])
      expect(headers.keys).to eq(%w[X-Values Set-Cookie])
      expect(headers.get_all(:set_cookie)).to eq(%w[c=1 d=2])
    end

    it 'returns no values for an empty array while keeping the joined value empty' do
      headers = described_class.new('X-Values' => [])

      expect(headers['X-Values']).to eq('')
      expect(headers.get_all('X-Values')).to eq([])
    end

    it 'forgets array values when the header is overwritten with a single value' do
      headers = described_class.new('X-Values' => %w[a b])

      headers['X-Values'] = 'only'

      expect(headers['X-Values']).to eq('only')
      expect(headers.get_all('X-Values')).to eq(['only'])
    end

    it 'forgets array values when the header is overwritten with a single-element array' do
      headers = described_class.new('X-Values' => %w[a b])

      headers['X-Values'] = ['only']

      expect(headers['X-Values']).to eq('only')
      expect(headers.get_all('X-Values')).to eq(['only'])
    end

    it 'keeps separate values from repeated lines in #parse' do
      headers = described_class.new
      headers.parse("HTTP/1.1 200 OK\r\nSet-Cookie: a=1; Path=/\r\nset-cookie: b=2; Expires=Wed, 21 Oct 2026 07:28:00 GMT\r\nContent-Type: text/plain\r\n\r\n")

      expect(headers['Set-Cookie']).to eq('a=1; Path=/, b=2; Expires=Wed, 21 Oct 2026 07:28:00 GMT')
      expect(headers.get_all('set-cookie')).to eq(['a=1; Path=/', 'b=2; Expires=Wed, 21 Oct 2026 07:28:00 GMT'])
      expect(headers.get_all('content-type')).to eq(['text/plain'])
    end

    it 'appends parsed lines to existing array and single values' do
      headers = described_class.new('X-Values' => %w[a b], 'X-Numbers' => 8)
      headers.parse("X-Values: c\r\nX-Numbers: 123\r\n")

      expect(headers['X-Values']).to eq('a, b, c')
      expect(headers.get_all('X-Values')).to eq(%w[a b c])
      expect(headers['X-Numbers']).to eq('8, 123')
      expect(headers.get_all('X-Numbers')).to eq(%w[8 123])
    end

    it 'does not mutate a frozen existing value when parsing a repeated line' do
      stored = '8'.freeze # rubocop:disable Style/RedundantFreeze
      headers = described_class.new('X-Numbers' => stored)
      headers.parse("X-Numbers: 123\r\n")

      expect(headers['X-Numbers']).to eq('8, 123')
      expect(headers.get_all('X-Numbers')).to eq(%w[8 123])
      expect(stored).to eq('8')
    end

    it 'keeps separate values through #merge!, #update, #merge and #replace' do
      original = described_class.new('Set-Cookie' => %w[a=1 b=2])
      hash_with_array = { 'Set-Cookie' => %w[c=3 d=4] }

      merged_with_headers = original.merge(described_class.new('Set-Cookie' => %w[e=5 f=6]))
      expect(merged_with_headers['Set-Cookie']).to eq('e=5, f=6')
      expect(merged_with_headers.get_all('Set-Cookie')).to eq(%w[e=5 f=6])

      merged = described_class.new('X-Other' => '1')
      merged.merge!(hash_with_array)
      expect(merged['Set-Cookie']).to eq('c=3, d=4')
      expect(merged.get_all('Set-Cookie')).to eq(%w[c=3 d=4])

      updated = described_class.new
      updated.update(original)
      expect(updated.get_all('Set-Cookie')).to eq(%w[a=1 b=2])

      replaced = described_class.new('X-Old' => %w[a b])
      replaced.replace(original)
      expect(replaced.get_all('Set-Cookie')).to eq(%w[a=1 b=2])
      expect(replaced.get_all('X-Old')).to eq([])
    end

    it 'keeps existing values when merging a Headers with a single value' do
      target = described_class.new('Set-Cookie' => %w[a=1 b=2])
      source = described_class.new('Set-Cookie' => 'c=3')

      target.merge!(source)

      expect(target['Set-Cookie']).to eq('c=3')
      expect(target.get_all('Set-Cookie')).to eq(['c=3'])
    end

    it 'keeps separate values when merging the same Headers object into itself' do
      headers = described_class.new('Set-Cookie' => %w[a=1 b=2])

      expect(headers.merge!(headers).get_all('Set-Cookie')).to eq(%w[a=1 b=2])
    end

    it 'copies separate values on #dup and #clone' do
      headers = described_class.new('Set-Cookie' => %w[a=1 b=2])

      [headers.dup, headers.clone].each do |copy|
        expect(copy.get_all('Set-Cookie')).to eq(%w[a=1 b=2])
      end

      headers['Set-Cookie'] = 'c=3'
      expect(headers.dup.get_all('Set-Cookie')).to eq(['c=3'])
    end

    it 'forgets separate values on #clear and #delete' do
      headers = described_class.new('Set-Cookie' => %w[a=1 b=2], 'X-Other' => '1')

      headers.delete('set-cookie')
      expect(headers.get_all('Set-Cookie')).to eq([])

      headers['X-More'] = %w[c d]
      headers.clear
      expect(headers.get_all('X-More')).to eq([])
    end

    it 'keeps separate values in sync when hash mutators remove other headers' do
      headers = described_class.new('Set-Cookie' => %w[a=1 b=2], 'X-Drop' => '3', 'X-Keep' => '4')
      headers.delete_if { |key, _| key == 'X-Drop' }
      expect(headers.get_all('Set-Cookie')).to eq(%w[a=1 b=2])

      headers.keep_if { |key, _| key != 'X-Keep' }
      expect(headers.get_all('Set-Cookie')).to eq(%w[a=1 b=2])

      headers['X-Raw'] = %w[x y]
      removed, = headers.shift
      expect(removed).to eq('Set-Cookie')
      expect(headers.get_all('Set-Cookie')).to eq([])
      expect(headers.get_all('X-Raw')).to eq(%w[x y])

      headers['X-Nil'] = nil
      headers.compact!
      expect(headers.get_all('X-Raw')).to eq(%w[x y])
      expect(headers.get_all('X-Nil')).to eq([])

      expect { headers.rehash }.not_to(change { headers.get_all('X-Raw') })
    end

    it 'forgets separate values when rejecting or selecting headers' do
      headers = described_class.new('X-Raw' => %w[a b], 'X-Other' => '1')
      headers.reject! { |key, _| key == 'X-Raw' }
      expect(headers.get_all('X-Raw')).to eq([])

      headers['X-Raw'] = %w[c d]
      headers.select! { |key, _| key == 'X-Other' }
      expect(headers.get_all('X-Raw')).to eq([])
    end

    it 're-indexes separate values on #transform_keys! with a block' do
      headers = described_class.new('X-Keep' => %w[a b], 'X-Drop' => '1')
      headers.transform_keys!(&:downcase)

      expect(headers.keys).to eq(%w[x-keep x-drop])
      expect(headers['X-KEEP']).to eq('a, b')
      expect(headers.get_all('x-keep')).to eq(%w[a b])
    end

    it 're-indexes separate values on #transform_keys! with a mapping' do
      headers = described_class.new('X-Raw' => %w[a b], 'X-Other' => '1')
      headers.transform_keys!('X-Raw' => 'Y-Renamed')

      expect(headers['y-renamed']).to eq('a, b')
      expect(headers.get_all('y-renamed')).to eq(%w[a b])
      expect(headers.get_all('X-Raw')).to eq([])
    end

    it 'drops separate values overwritten when #transform_keys! maps two keys to one' do
      headers = described_class.new('X-Raw' => %w[a b], 'X-Other' => '1')
      headers.transform_keys! { |_key| 'X-Same' }

      expect(headers['X-Same']).to eq('1')
      expect(headers.get_all('X-Same')).to eq(['1'])
    end
  end
end
