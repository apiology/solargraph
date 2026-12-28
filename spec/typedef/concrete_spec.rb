# frozen_string_literal: true

describe Solargraph::Typedef::Concrete do
  describe '#expand' do
    it 'folds a Concrete that a base token expands to into the result' do
      type = described_class.new('foo', 'Integer').expand('foo' => described_class.new('Array'))
      expect([type.base.class, type.to_s]).to eq([Solargraph::Typedef::Path, 'Array[Integer]'])
    end

    it 'returns the union a base token expands to' do
      union = Solargraph::Typedef::Typeset.new([described_class.new('String'), described_class.new('Symbol')])
      type = described_class.new('self').expand('self' => union)
      expect([type.class, type.to_s]).to eq([Solargraph::Typedef::Typeset, 'String | Symbol'])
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
    it 'is true only for void' do
      expect(%w[void String].map { |name| described_class.new(name).void? }).to eq([true, false])
    end
  end

  describe '#duck_type?' do
    it 'is true only for a type that names a method' do
      expect(%w[#to_s String].map { |name| described_class.new(name).duck_type? }).to eq([true, false])
    end
  end

  describe '#tuple?' do
    it 'is true only for Tuple, including a fixed-parameter Array' do
      fixed = Solargraph::ComplexType.parse('Array(String, Integer)').to_typedef_typeset.types.first
      types = [described_class.new('Tuple'), fixed, described_class.new('Array')]
      expect(types.map(&:tuple?)).to eq([true, true, false])
    end
  end
end
