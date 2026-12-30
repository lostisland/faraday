# frozen_string_literal: true

require 'rack/utils'

RSpec.describe Faraday::NestedParamsEncoder do
  it_behaves_like 'a params encoder'

  around do |example|
    original_param_depth_limit = described_class.param_depth_limit
    example.run
  ensure
    described_class.param_depth_limit = original_param_depth_limit
  end

  it 'decodes arrays' do
    query    = 'a[1]=one&a[2]=two&a[3]=three'
    expected = { 'a' => %w[one two three] }
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes arrays with ten or more indices in numeric order' do
    query    = (0..11).map { |i| "a[#{i}]=v#{i}" }.join('&')
    expected = { 'a' => (0..11).map { |i| "v#{i}" } }
    expect(subject.decode(query)).to eq(expected)
  end

  it 'keeps array order when round-tripping with array indices' do
    Faraday::NestedParamsEncoder.array_indices = true
    params = { 'a' => (1..12).to_a.map(&:to_s) }
    expect(subject.decode(subject.encode(params))).to eq(params)
  ensure
    Faraday::NestedParamsEncoder.array_indices = false
  end

  it 'decodes hashes' do
    query    = 'a[b1]=one&a[b2]=two&a[b][c]=foo'
    expected = { 'a' => { 'b1' => 'one', 'b2' => 'two', 'b' => { 'c' => 'foo' } } }
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes nested arrays rack compat' do
    query    = 'a[][one]=1&a[][two]=2&a[][one]=3&a[][two]=4'
    expected = Rack::Utils.parse_nested_query(query)
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes a hash nested in an array rack compat' do
    query    = 'a[][b][c]=d'
    expected = Rack::Utils.parse_nested_query(query)
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes an array nested in a hash nested in an array rack compat' do
    query    = 'a[][b][]=x&a[][b][]=y'
    expected = Rack::Utils.parse_nested_query(query)
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes what it encodes for a hash nested in an array' do
    params = { 'a' => [{ 'b' => { 'c' => 'd' } }] }
    expect(subject.decode(subject.encode(params))).to eq(params)
  end

  it 'decodes what it encodes for an array nested in a hash nested in an array' do
    params = { 'a' => [{ 'b' => %w[x y] }] }
    expect(subject.decode(subject.encode(params))).to eq(params)
  end

  it 'decodes what it encodes for a hash with several keys nested in an array' do
    params = { 'a' => [{ 'b' => { 'c' => 'd', 'e' => %w[f g] } }, { 'b' => { 'c' => 'h' } }] }
    expect(subject.decode(subject.encode(params))).to eq(params)
  end

  it 'decodes nested array mixed types' do
    query    = 'a[][one]=1&a[]=2&a[]=&a[]'
    expected = Rack::Utils.parse_nested_query(query)
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes nested ignores invalid array' do
    query    = '[][a]=1&b=2'
    expected = { 'a' => '1', 'b' => '2' }
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes nested ignores repeated array notation' do
    query    = 'a[][][]=1'
    expected = { 'a' => ['1'] }
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes nested ignores malformed keys' do
    query    = '=1&[]=2'
    expected = {}
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes nested subkeys dont have to be in brackets' do
    query    = 'a[b]c[d]e=1'
    expected = { 'a' => { 'b' => { 'c' => { 'd' => { 'e' => '1' } } } } }
    expect(subject.decode(query)).to eq(expected)
  end

  it 'allows nested params within the configured depth limit' do
    described_class.param_depth_limit = 3

    expect(subject.decode('a[b][c]=1')).to eq({ 'a' => { 'b' => { 'c' => '1' } } })
  end

  it 'raises a controlled error when nested params exceed the depth limit' do
    described_class.param_depth_limit = 2

    expect { subject.decode('a[b][c]=1') }.to raise_error(
      Faraday::Error,
      'exceeded nested parameter depth limit of 2'
    )
  end

  it 'allows disabling the nested params depth limit' do
    described_class.param_depth_limit = nil

    expect(subject.decode('a[b][c][d]=1')).to eq({ 'a' => { 'b' => { 'c' => { 'd' => '1' } } } })
  end

  it 'decodes nested final value overrides any type' do
    query    = 'a[b][c]=1&a[b]=2'
    expected = { 'a' => { 'b' => '2' } }
    expect(subject.decode(query)).to eq(expected)
  end

  it 'encodes rack compat' do
    params   = { a: [{ one: '1', two: '2' }, '3', ''] }
    result   = Faraday::Utils.unescape(Faraday::NestedParamsEncoder.encode(params)).split('&')
    escaped = Rack::Utils.build_nested_query(params)
    expected = Rack::Utils.unescape(escaped).split('&')
    expect(result).to match_array(expected)
  end

  it 'encodes empty string array value' do
    expected = 'baz=&foo%5Bbar%5D='
    result = Faraday::NestedParamsEncoder.encode(foo: { bar: '' }, baz: '')
    expect(result).to eq(expected)
  end

  it 'encodes nil array value' do
    expected = 'baz&foo%5Bbar%5D'
    result = Faraday::NestedParamsEncoder.encode(foo: { bar: nil }, baz: nil)
    expect(result).to eq(expected)
  end

  it 'encodes empty array value' do
    expected = 'baz%5B%5D&foo%5Bbar%5D%5B%5D'
    result = Faraday::NestedParamsEncoder.encode(foo: { bar: [] }, baz: [])
    expect(result).to eq(expected)
  end

  it 'skips empty hash values like Rack' do
    params = { a: {}, b: 1, c: { d: {} } }
    expect(subject.encode(params)).to eq('b=1')
    expect(Rack::Utils.build_nested_query(params)).to eq('b=1')
  end

  it 'skips empty hash values between other values' do
    expect(subject.encode({ a: 1, b: {}, c: 2 })).to eq('a=1&c=2')
  end

  # Rack leaves a stray "&" here.
  it 'skips empty hashes inside an array' do
    expect(subject.encode({ a: [{}, 1, {}, 2] })).to eq('a%5B%5D=1&a%5B%5D=2')
    expect(subject.encode({ a: [{}, {}], b: 1 })).to eq('b=1')
  end

  it 'encodes boolean values' do
    params = { a: true, b: false }
    expect(subject.encode(params)).to eq('a=true&b=false')
  end

  it 'encodes boolean values in array' do
    params = { a: [true, false] }
    expect(subject.encode(params)).to eq('a%5B%5D=true&a%5B%5D=false')
  end

  it 'encodes params with keys of different types' do
    expect(subject.encode({ 1 => 'a', 'b' => 2 })).to eq('1=a&b=2')
  end

  it 'sorts numeric keys as numbers' do
    expect(subject.encode({ 10 => 'a', 2 => 'b', 2.5 => 'c' })).to eq('2=b&2.5=c&10=a')
  end

  it 'sorts keys of different types as strings, whatever the order they were added in' do
    [2, 10, '1a'].permutation do |keys|
      expect(subject.encode(keys.to_h { |key| [key, 'x'] })).to eq('10=x&1a=x&2=x')
    end
  end

  it 'encodes params with symbol and string keys that stringify to the same key' do
    encoded = subject.encode({ a: [1], 'a' => { b: 2 } })
    expect(encoded.split('&').sort).to eq(['a%5B%5D=1', 'a%5Bb%5D=2'].sort)
  end

  it 'encodes nested params with symbol and string keys that stringify to the same key' do
    encoded = subject.encode({ a: { x: [1], 'x' => { y: 2 } } })
    expect(encoded.split('&').sort).to eq(['a%5Bx%5D%5B%5D=1', 'a%5Bx%5D%5By%5D=2'].sort)
  end

  it 'encodes unsorted when asked' do
    params = { b: false, a: true }
    expect(subject.encode(params)).to eq('a=true&b=false')
    Faraday::NestedParamsEncoder.sort_params = false
    expect(subject.encode(params)).to eq('b=false&a=true')
    Faraday::NestedParamsEncoder.sort_params = true
  end

  it 'escapes spaces, plus signs and unicode in nested keys and values' do
    params = { 'q r' => { 'café' => ['a+b', 'c d', nil], 'x' => '' }, '%' => '100%' }
    expect(subject.encode(params)).to eq(
      '%25=100%25&q+r%5Bcaf%C3%A9%5D%5B%5D=a%2Bb&q+r%5Bcaf%C3%A9%5D%5B%5D=c+d&q+r%5Bcaf%C3%A9%5D%5B%5D&q+r%5Bx%5D='
    )
  end

  it 'encodes arrays indices when asked' do
    params = { a: [0, 1, 2] }
    expect(subject.encode(params)).to eq('a%5B%5D=0&a%5B%5D=1&a%5B%5D=2')
    Faraday::NestedParamsEncoder.array_indices = true
    expect(subject.encode(params)).to eq('a%5B0%5D=0&a%5B1%5D=1&a%5B2%5D=2')
    Faraday::NestedParamsEncoder.array_indices = false
  end

  shared_examples 'a wrong decoding' do
    it do
      expect { subject.decode(query) }.to raise_error(TypeError) do |e|
        expect(e.message).to eq(error_message)
      end
    end
  end

  context 'when expecting hash but getting string' do
    let(:query) { 'a=1&a[b]=2' }
    let(:error_message) { "expected Hash (got String) for param `a'" }
    it_behaves_like 'a wrong decoding'
  end

  context 'when expecting hash but getting array' do
    let(:query) { 'a[]=1&a[b]=2' }
    let(:error_message) { "expected Hash (got Array) for param `a'" }
    it_behaves_like 'a wrong decoding'
  end

  context 'when expecting nested hash but getting non nested' do
    let(:query) { 'a[b]=1&a[b][c]=2' }
    let(:error_message) { "expected Hash (got String) for param `b'" }
    it_behaves_like 'a wrong decoding'
  end

  context 'when expecting array but getting hash' do
    let(:query) { 'a[b]=1&a[]=2' }
    let(:error_message) { "expected Array (got Hash) for param `a'" }
    it_behaves_like 'a wrong decoding'
  end

  context 'when expecting array but getting string' do
    let(:query) { 'a=1&a[]=2' }
    let(:error_message) { "expected Array (got String) for param `a'" }
    it_behaves_like 'a wrong decoding'
  end
end
