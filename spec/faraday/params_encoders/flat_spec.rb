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

  it 'encodes params with symbol and string keys that stringify to the same key' do
    encoded = subject.encode({ a: [1], 'a' => { b: 2 } })
    expect(encoded.split('&').sort).to eq(['a=1', 'a=%7B%3Ab%3D%3E2%7D'].sort)
  end

  it 'encodes unsorted when asked' do
    params = { b: false, a: true }
    expect(subject.encode(params)).to eq('a=true&b=false')
    Faraday::FlatParamsEncoder.sort_params = false
    expect(subject.encode(params)).to eq('b=false&a=true')
    Faraday::FlatParamsEncoder.sort_params = true
  end
end
