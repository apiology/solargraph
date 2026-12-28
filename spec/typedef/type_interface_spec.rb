# frozen_string_literal: true

# The Typedef classes answer the questions lib/ asks of any
# Solargraph::Type the same way ComplexType and UniqueType do.
describe Solargraph::Type do
  let(:api_map) { Solargraph::ApiMap.new }

  # @param name [String]
  # @param params [Array<Solargraph::Type>]
  def concrete name, *params
    Solargraph::Typedef::Concrete.new(Solargraph::Typedef.tokenize(name), *params)
  end

  # @param types [Array<Solargraph::Type>]
  def union *types
    Solargraph::Typedef::Typeset.new(types)
  end

  describe '#qualify' do
    let(:api_map) do
      Solargraph::ApiMap.new.tap do |map|
        map.map(Solargraph::Source.load_string('module Outer; class Foo; end; class Bar; end; end', 'test.rb'))
      end
    end

    it 'qualifies the base and params of a concrete type, rooted, as a Typeset' do
      result = concrete('Array', concrete('Foo')).qualify(api_map, 'Outer')
      expect([result.class, result.to_s_for_complex_type]).to eq([Solargraph::Typedef::Typeset, '::Array<::Outer::Foo>'])
    end

    it 'qualifies every type in a union' do
      result = union(concrete('Foo'), concrete('Bar'), concrete('nil')).qualify(api_map, 'Outer')
      expect(result.to_s_for_complex_type).to eq('::Outer::Foo, ::Outer::Bar, nil')
    end

    it 'is undefined when a type in the union does not resolve' do
      expect(union(concrete('Foo'), concrete('Missing')).qualify(api_map, 'Outer')).to be_undefined
    end

    it 'is undefined for an undefined type in the union' do
      expect(union(concrete('Foo'), Solargraph::Typedef::Concrete::UNDEFINED).qualify(api_map, 'Outer')).to be_undefined
    end
  end
end
