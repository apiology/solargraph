# frozen_string_literal: true

describe Solargraph::ComplexType do
  describe '#self_for' do
    it 'replaces a member naming the enclosing class with self, keeping order' do
      expect(described_class.parse('::Foo', 'nil').self_for('::Foo').rooted_tags).to eq('self, nil')
    end

    it 'leaves the enclosing class in type parameters' do
      expect(described_class.parse('::Array<::Foo>', 'nil').self_for('::Foo').rooted_tags).to eq('::Array<::Foo>, nil')
    end

    it 'drops a duplicate self' do
      expect(described_class.parse('self', '::Foo').self_for('::Foo').rooted_tags).to eq('self')
    end

    it 'gives self for a single type naming the enclosing class' do
      expect(described_class.parse('::Foo').items.first.self_for('::Foo').rooted_tags).to eq('self')
    end

    it 'leaves a single type naming another class as it is' do
      type = described_class.parse('::Bar').items.first
      expect(type.self_for('::Foo')).to be(type)
    end
  end
end
