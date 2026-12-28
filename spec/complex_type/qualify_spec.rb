# frozen_string_literal: true

# ComplexType#qualify and ApiMap::Constants#qualify_type resolve every
# type in a union, not only the first.
describe Solargraph::ComplexType do
  let(:source) do
    Solargraph::Source.load_string(%(
      module Outer
        class Foo; end
        class Bar; end
        Alias = Foo
      end
    ), 'test.rb')
  end

  describe '#qualify' do
    let(:api_map) { Solargraph::ApiMap.new.tap { |map| map.map(source) } }

    it 'qualifies every type in a union, rooted' do
      expect(described_class.parse('Foo', 'Bar').qualify(api_map, 'Outer').rooted_tags).to eq('::Outer::Foo, ::Outer::Bar')
    end

    # ComplexType.new turns a union with an undefined type into undefined,
    # as Steep turns a union with untyped into untyped
    it 'collapses to undefined when a type in the union does not resolve' do
      expect(described_class.parse('Foo', 'Missing').qualify(api_map, 'Outer')).to be_undefined
    end

    it 'follows a constant alias' do
      expect(described_class.parse('Alias').qualify(api_map, 'Outer').rooted_tags).to eq('::Outer::Foo')
    end
  end

  describe 'ApiMap::Constants#qualify_type' do
    let(:constants) { Solargraph::ApiMap::Constants.new(Solargraph::ApiMap::Store.new(Solargraph::SourceMap.map(source).pins)) }

    it 'qualifies every type in a union' do
      type = constants.qualify_type(described_class.parse('Foo', 'Bar'), 'Outer')
      expect(type.rooted_tags).to eq('::Outer::Foo, ::Outer::Bar')
    end

    it 'leaves types whose names are not constants as they are' do
      type = constants.qualify_type(described_class.parse('Foo', 'nil', 'self', 'true', '_ToS', 'Boolean', 'void'), 'Outer')
      expect(type.rooted_tags).to eq('::Outer::Foo, nil, self, true, _ToS, Boolean, void')
    end

    it 'leaves type parameters as written' do
      expect(constants.qualify_type(described_class.parse('Foo<Bar>'), 'Outer').rooted_tags).to eq('::Outer::Foo<Bar>')
    end

    it 'follows a constant alias' do
      expect(constants.qualify_type(described_class.parse('Alias'), 'Outer').rooted_tags).to eq('::Outer::Foo')
    end

    it 'is nil when a type in the union does not resolve' do
      expect(constants.qualify_type(described_class.parse('Foo', 'Missing'), 'Outer')).to be_nil
    end

    it 'is nil for an undefined type' do
      expect(constants.qualify_type(described_class.parse('undefined'), 'Outer')).to be_nil
    end
  end
end
