# frozen_string_literal: true

require 'rack/utils'

RSpec.describe Faraday::FlatParamsEncoder do
  it_behaves_like 'a params encoder'

  it 'decodes arrays' do
    query = 'a=one&a=two&a=three'
    expected = { 'a' => %w[one two three] }
    expect(subject.decode(query)).to eq(expected)
  end

  it 'decodes boolean values' do
    query = 'a=true&b=false'
    expected = { 'a' => 'true', 'b' => 'false' }
    expect(subject.decode(query)).to eq(expected)
  end

  it 'encodes boolean values' do
    params = { a: true, b: false }
    expect(subject.encode(params)).to eq('a=true&b=false')
  end

  it 'encodes boolean values in array' do
    params = { a: [true, false] }
    expect(subject.encode(params)).to eq('a=true&a=false')
  end

  it 'encodes empty array in hash' do
    params = { a: [] }
    expect(subject.encode(params)).to eq('a=')
  end

  it 'escapes spaces, plus signs and unicode in keys and values' do
    params = { 'q r' => ['a+b', 'c d', nil], 'é' => '' }
    expect(subject.encode(params)).to eq('q+r=a%2Bb&q+r=c+d&q+r=&%C3%A9=')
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
    # The inspect format of a Hash depends on the Ruby version.
    expect(encoded.split('&')).to contain_exactly('a=1', "a=#{subject.escape({ b: 2 })}")
  end

  it 'encodes unsorted when asked' do
    params = { b: false, a: true }
    expect(subject.encode(params)).to eq('a=true&b=false')
    Faraday::FlatParamsEncoder.sort_params = false
    expect(subject.encode(params)).to eq('b=false&a=true')
    Faraday::FlatParamsEncoder.sort_params = true
  end
end
