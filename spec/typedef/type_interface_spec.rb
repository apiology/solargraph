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

    it 'offers the methods of NilClass for nil' do
      expect(concrete('nil').reachable_methods(api_map).map(&:path)).to include('NilClass#nil?')
    end

    it 'offers the methods of Array for a tuple' do
      expect(concrete('Tuple').reachable_methods(api_map).map(&:path)).to include('Array#first')
    end

    it 'offers nothing for an undefined type' do
      expect(Solargraph::Typedef::Concrete::UNDEFINED.reachable_methods(api_map)).to eq([])
    end

    it 'gives a UniqueType and a Concrete for Class<Foo> the same pin for a class method' do
      api_map.map Solargraph::Source.load_string(%(
        class Foo
          def self.mk; end
        end
      ))
      by_unique = Solargraph::ComplexType.parse('Class<::Foo>').first.reachable_methods(api_map).find { |pin| pin.name == 'mk' }
      by_concrete = concrete('Class', '::Foo').reachable_methods(api_map).find { |pin| pin.name == 'mk' }
      expect(by_concrete.path).to eq('Foo.mk')
      expect(by_unique).to equal(by_concrete)
    end

    it 'pools the methods of every type in a union' do
      pins = union(concrete('::String'), concrete('::Symbol')).reachable_methods(api_map)
      expect(pins.map(&:path)).to include('String#upcase', 'Symbol#to_proc')
    end
  end

  describe '#callable_methods' do
    let(:root) { Solargraph::ComplexType::ROOT }

    {
      'Concrete' => -> { concrete('::String') },
      'Typeset' => -> { union(concrete('::String')) },
      'ComplexType' => -> { Solargraph::ComplexType.parse('::String') },
      'UniqueType' => -> { Solargraph::ComplexType.parse('::String').first }
    }.each do |kind, type|
      it "leaves out private methods called on another object for a #{kind}" do
        methods = instance_exec(&type).callable_methods(api_map, root, self_receiver: false)
        expect(methods['upcase'].map(&:path)).to eq(['String#upcase'])
        expect(methods).not_to have_key('puts')
      end

      it "keeps private methods called on self for a #{kind}" do
        methods = instance_exec(&type).callable_methods(api_map, root, self_receiver: true)
        expect(methods['puts'].map(&:path)).to eq(['Kernel#puts'])
      end
    end

    it 'gives each name of a concrete type the one definition a call runs' do
      methods = concrete('::String').callable_methods(api_map, root, self_receiver: false)
      expect(methods['to_s'].map(&:path)).to eq(['String#to_s'])
    end

    {
      'Typeset' => -> { union(concrete('::String'), concrete('::Symbol')) },
      'ComplexType' => -> { Solargraph::ComplexType.parse('::String, ::Symbol') }
    }.each do |kind, type|
      it "pools the definitions of every type in a #{kind}" do
        methods = instance_exec(&type).callable_methods(api_map, root, self_receiver: false)
        expect(methods['to_s'].map(&:path)).to contain_exactly('String#to_s', 'Symbol#to_s')
        expect(methods.keys).to include('upcase', 'to_proc')
      end
    end
  end

  describe '#definition_pins' do
    it 'answers with the pins of the class a concrete type names' do
      expect(concrete('::String').definition_pins(api_map).map(&:path)).to eq(['String'])
    end

    it 'answers with the pins of the class a Class type names' do
      expect(concrete('Class', union(concrete('::String'))).definition_pins(api_map).map(&:path)).to eq(['String'])
    end

    { 'nil' => 'NilClass', '#to_s' => 'Object', 'Tuple' => 'Array' }.each do |name, path|
      it "answers with #{path} for #{name}" do
        expect(concrete(name).definition_pins(api_map).map(&:path)).to eq([path])
      end
    end

    {
      'Concrete' => -> { concrete('::String') },
      'Typeset' => -> { union(concrete('::String')) },
      'ComplexType' => -> { Solargraph::ComplexType.parse('String') },
      'UniqueType' => -> { Solargraph::ComplexType.parse('String').first }
    }.each do |kind, type|
      it "answers with a Set for a #{kind}" do
        expect(instance_exec(&type).definition_pins(api_map)).to be_a(Set)
      end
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

    it 'offers nothing for an undefined type' do
      expect(Solargraph::Typedef::Concrete::UNDEFINED.reachable_constants(api_map, '')).to eq([])
    end

    it 'offers nothing for void' do
      expect(concrete('void').reachable_constants(api_map, '')).to eq([])
    end

    it 'pools the constants of every type in a union' do
      type = union(concrete('::File'), concrete('Class', union(concrete('::Float'))))
      expect(type.reachable_constants(api_map, '').map(&:path)).to include('File::SEPARATOR', 'Float::INFINITY')
    end
  end
end
