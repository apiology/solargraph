# frozen_string_literal: true

describe Solargraph::Source::Chain::Variable do
  it 'resolves the instance variables of its name in the context of the name pin' do
    closure = Solargraph::Pin::Namespace.new(name: 'Foo', source: :closure)
    methpin = Solargraph::Pin::Method.new(closure: closure, name: 'imeth', scope: :instance, source: :methpin)
    foo_pin = Solargraph::Pin::InstanceVariable.new(closure: methpin, name: '@foo', source: :foo_pin)
    bar_pin = Solargraph::Pin::InstanceVariable.new(closure: methpin, name: '@bar', source: :bar_pin)
    class_foo_pin = Solargraph::Pin::InstanceVariable.new(closure: closure, name: '@foo', source: :class_foo_pin)
    api_map = Solargraph::ApiMap.new
    api_map.index [closure, methpin, foo_pin, bar_pin, class_foo_pin]

    pins = described_class.new('@foo').resolve(api_map, methpin, [])
    expect(pins).to eq([foo_pin])
  end
end
