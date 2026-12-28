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

    it 'offers nothing for an undefined type' do
      expect(Solargraph::Typedef::Concrete::UNDEFINED.reachable_methods(api_map)).to eq([])
    end

    it 'pools the methods of every type in a union' do
      pins = union(concrete('::String'), concrete('::Symbol')).reachable_methods(api_map)
      expect(pins.map(&:path)).to include('String#upcase', 'Symbol#to_proc')
    end

    # The String and Symbol lookups return distinct but equal Kernel#=== pins
    it 'lists a method that several types in a union share once' do
      types = [union(concrete('::String'), concrete('::Symbol')), Solargraph::ComplexType.parse('String, Symbol')]
      counts = types.map { |type| type.reachable_methods(api_map).count { |pin| pin.path == 'Kernel#===' } }
      expect(counts).to eq([1, 1])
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

    it 'pools the constants of every type in a union without repeats' do
      type = union(concrete('::File'), concrete('Class', union(concrete('::File'))))
      expect(type.reachable_constants(api_map, '')).to eq(concrete('::File').reachable_constants(api_map, ''))
    end
  end
end
