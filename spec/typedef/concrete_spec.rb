# frozen_string_literal: true

describe Solargraph::Typedef::Concrete do
  describe '#expand' do
    it 'uses the base and params of the Concrete a base token expands to' do
      type = described_class.new('foo', 'Integer').expand('foo' => described_class.new('Array'))
      expect(type.base).to be_a(Solargraph::Typedef::Path)
      expect(type.to_s).to eq('Array[Integer]')
    end

    it 'returns the union a base token expands to' do
      union = Solargraph::Typedef::Typeset.new([described_class.new('String'), described_class.new('Symbol')])
      type = described_class.new('self').expand('self' => union)
      expect(type).to be_a(Solargraph::Typedef::Typeset)
      expect(type.to_s).to eq('String | Symbol')
    end

    it 'resolves simple named tokens to paths' do
      named_values = { 'foo' => 'String' }
      type = described_class.new('foo')
      resolved = type.expand(named_values)
      expect(resolved.to_s).to eq('String')
    end

    it 'resolves simple named tokens to rooted paths' do
      named_values = { 'foo' => '::String' }
      type = described_class.new('foo')
      resolved = type.expand(named_values)
      expect(resolved.to_s).to eq('String')
      expect(resolved).to be_resolved
    end

    it 'returns unresolved types' do
      named_values = { 'foo' => 'String' }
      type = described_class.new('bar')
      unresolved = type.expand(named_values)
      expect(unresolved.to_s).to eq('bar')
      expect(unresolved).not_to be_resolved
    end
  end

  describe '#generic?' do
    it 'is true if any parameter is generic' do
      type = Solargraph::ComplexType.parse('Array<generic<T>>').to_typedef_typeset
      expect(type).to be_generic
    end

    it 'is false if no parameters are generic' do
      type = Solargraph::ComplexType.parse('Array<String>').to_typedef_typeset
      expect(type).not_to be_generic
    end
  end

  describe '#void?' do
    it 'is true for void' do
      expect(described_class.new('void')).to be_void
    end

    it 'is false for a class' do
      expect(described_class.new('String')).not_to be_void
    end
  end

  describe '#duck_type?' do
    it 'is true for a type that names a method' do
      expect(described_class.new('#to_s')).to be_duck_type
    end

    it 'is false for a class' do
      expect(described_class.new('String')).not_to be_duck_type
    end
  end

  describe '#tuple?' do
    it 'is true for Tuple' do
      expect(described_class.new('Tuple')).to be_tuple
    end

    it 'is true for a fixed-parameter Array' do
      expect(Solargraph::ComplexType.parse('Array(String, Integer)').to_typedef_typeset.types.first).to be_tuple
    end

    it 'is false for Array' do
      expect(described_class.new('Array')).not_to be_tuple
    end
  end
end
