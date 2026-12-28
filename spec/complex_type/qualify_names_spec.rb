# frozen_string_literal: true

# #qualify_names hands the name of each constant a type names to the
# block and rebuilds the type from the answers;
# ApiMap::Constants#qualify_type uses it to resolve every type in a
# union, not only the first.
describe Solargraph::ComplexType do
  describe '#qualify_names' do
    it 'renames each type in the union to what the block returns for its name, rooted' do
      type = described_class.parse('Foo', 'Bar')
      result = type.qualify_names { |name| "Outer::#{name}" }
      expect(result.rooted_tags).to eq('::Outer::Foo, ::Outer::Bar')
    end

    it 'is nil when the block cannot resolve any one type in the union' do
      type = described_class.parse('Foo', 'Bar')
      expect(type.qualify_names { |name| name == 'Bar' ? nil : name }).to be_nil
    end

    it 'yields rooted names with their leading ::' do
      names = []
      described_class.parse('::Foo').qualify_names { |name| names.push(name) && 'Foo' }
      expect(names).to eq(['::Foo'])
    end

    it 'yields only types that name a constant' do
      names = []
      type = described_class.parse('Foo', 'nil', 'self', 'true', '_ToS', 'Boolean', 'void')
      result = type.qualify_names { |name| names.push(name) && name }
      expect([names, result.rooted_tags]).to eq([['Foo'], '::Foo, nil, self, true, _ToS, Boolean, void'])
    end

    it 'is nil for an undefined type in the union' do
      expect(described_class.parse('Foo', 'undefined').qualify_names { |name| name }).to be_nil
    end
  end

  describe 'ApiMap::Constants#qualify_type' do
    let(:constants) do
      source_map = Solargraph::SourceMap.load_string(%(
        module Outer
          class Foo; end
          class Bar; end
        end
      ), 'test.rb')
      Solargraph::ApiMap::Constants.new(Solargraph::ApiMap::Store.new(source_map.pins))
    end

    it 'qualifies every type in a union' do
      type = constants.qualify_type(described_class.parse('Foo', 'Bar'), 'Outer')
      expect(type.rooted_tags).to eq('::Outer::Foo, ::Outer::Bar')
    end

    it 'leaves types that name no constant as they are' do
      type = constants.qualify_type(described_class.parse('Foo', 'nil', 'self'), 'Outer')
      expect(type.rooted_tags).to eq('::Outer::Foo, nil, self')
    end

    it 'is nil when a type in the union does not resolve' do
      expect(constants.qualify_type(described_class.parse('Foo', 'Missing'), 'Outer')).to be_nil
    end

    it 'qualifies every type in a Typedef union' do
      foo = Solargraph::Typedef::Concrete.new('Foo')
      bar = Solargraph::Typedef::Concrete.new('Bar')
      type = constants.qualify_type(Solargraph::Typedef::Typeset.new([foo, bar]), 'Outer')
      expect(type.types.map(&:to_s_for_complex_type)).to eq(['::Outer::Foo', '::Outer::Bar'])
    end

    it 'is nil when a type in a Typedef union does not resolve' do
      foo = Solargraph::Typedef::Concrete.new('Foo')
      missing = Solargraph::Typedef::Concrete.new('Missing')
      expect(constants.qualify_type(Solargraph::Typedef::Typeset.new([foo, missing]), 'Outer')).to be_nil
    end
  end
end
