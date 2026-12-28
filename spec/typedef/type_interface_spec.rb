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

  describe '#reachable_methods' do
    it 'offers the instance methods of a concrete type' do
      pins = concrete('::String').reachable_methods(api_map)
      expect(pins.map(&:path)).to include('String#upcase')
    end

    it 'offers the class methods of the class a Class type names' do
      pins = concrete('Class', union(concrete('::String'))).reachable_methods(api_map)
      expect(pins.map(&:path)).to include('String.try_convert')
    end

    it 'offers the class methods of a class named by a bare path' do
      pins = concrete('Class', '::String').reachable_methods(api_map)
      expect(pins.map(&:path)).to include('String.try_convert')
    end

    it 'offers the instance methods of Class for a bare Class' do
      pins = concrete('::Class').reachable_methods(api_map)
      expect(pins.map(&:path)).to include('Class#new')
    end

    it 'offers the methods of NilClass for nil and of Array for a tuple' do
      paths = %w[nil Tuple].map { |name| concrete(name).reachable_methods(api_map).map(&:path) }
      expect([paths[0].include?('NilClass#nil?'), paths[1].include?('Array#first')]).to eq([true, true])
    end

    it 'offers nothing for an undefined type' do
      expect(Solargraph::Typedef::Concrete::UNDEFINED.reachable_methods(api_map)).to eq([])
    end

    it 'pools the methods of every type in a union' do
      pins = union(concrete('::String'), concrete('::Symbol')).reachable_methods(api_map)
      expect(pins.map(&:path)).to include('String#upcase', 'Symbol#to_proc')
    end
  end

  describe '#definition_pins' do
    it 'answers with the pins of the class a concrete type names' do
      expect(concrete('::String').definition_pins(api_map).map(&:path)).to eq(['String'])
    end

    it 'answers with the pins of the class a Class type names' do
      expect(concrete('Class', union(concrete('::String'))).definition_pins(api_map).map(&:path)).to eq(['String'])
    end

    it 'answers with NilClass for nil, Object for a duck type and Array for a tuple' do
      paths = %w[nil #to_s Tuple].map { |name| concrete(name).definition_pins(api_map).map(&:path) }
      expect(paths).to eq([['NilClass'], ['Object'], ['Array']])
    end

    it 'answers with a Set for every kind of type' do
      types = [concrete('::String'), union(concrete('::String')), Solargraph::ComplexType.parse('String'),
               Solargraph::ComplexType.parse('String').first]
      expect(types.map { |type| type.definition_pins(api_map).class }.uniq).to eq([Set])
    end

    it 'answers with the pins of every type in a union' do
      type = union(concrete('::String'), concrete('Class', union(concrete('::Symbol'))))
      expect(type.definition_pins(api_map).map(&:path)).to contain_exactly('String', 'Symbol')
    end
  end

  describe '#reachable_constants' do
    it 'offers the constants under the namespace of a concrete type' do
      expect(concrete('::File').reachable_constants(api_map, '').map(&:path)).to include('File::SEPARATOR')
    end

    it 'offers the constants under the class a Class type names' do
      pins = concrete('Class', union(concrete('::File'))).reachable_constants(api_map, '')
      expect(pins.map(&:path)).to include('File::SEPARATOR')
    end

    it 'offers nothing for an undefined type or void' do
      types = [Solargraph::Typedef::Concrete::UNDEFINED, concrete('void')]
      expect(types.map { |type| type.reachable_constants(api_map, '') }).to eq([[], []])
    end

    it 'pools the constants of every type in a union' do
      type = union(concrete('::File'), concrete('Class', union(concrete('::Float'))))
      expect(type.reachable_constants(api_map, '').map(&:path)).to include('File::SEPARATOR', 'Float::INFINITY')
    end
  end
end
