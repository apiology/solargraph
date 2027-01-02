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

  describe '#order_nil_last' do
    it 'moves nil to the end of a union and keeps the other members in order' do
      type = union(concrete('nil'), concrete('String'), concrete('Integer'))
      expect(type.order_nil_last.to_s).to eq('String | Integer | nil')
    end

    it 'leaves a concrete type as it is' do
      type = concrete('nil')
      expect(type.order_nil_last).to be(type)
    end
  end

  describe '#reachable_method_stack' do
    it 'answers with the method stack' do
      expect(concrete('::String').reachable_method_stack(api_map, 'upcase').map(&:path)).to eq(['String#upcase'])
    end

    it 'looks up class methods on a Class type' do
      pins = concrete('Class', union(concrete('::String'))).reachable_method_stack(api_map, 'try_convert')
      expect(pins.map(&:path)).to eq(['String.try_convert'])
    end

    it 'looks up class methods on a Class type built with a bare name' do
      pins = concrete('Class', '::String').reachable_method_stack(api_map, 'try_convert')
      expect(pins.map(&:path)).to eq(['String.try_convert'])
    end

    it 'answers empty when the type does not define the method' do
      expect(concrete('::String').reachable_method_stack(api_map, 'frobnicate')).to eq([])
    end

    it 'answers with a duck method for the method a duck type names' do
      expect(concrete('#frobnicate').reachable_method_stack(api_map, 'frobnicate').map(&:name)).to eq(['frobnicate'])
    end

    it 'resolves generics from the type parameters' do
      pin = concrete('::Array', union(concrete('::String'))).reachable_method_stack(api_map, 'delete_at').first
      expect(pin.return_type.to_s).to eq('String, nil')
    end
  end

  describe '#call_return_type' do
    it 'yields a concrete type with its method pin and answers with the block result' do
      yielded = []
      result = concrete('::String').call_return_type('upcase', api_map) do |receiver, method_pin|
        yielded << [receiver.to_s, method_pin.path]
        concrete('::Symbol')
      end
      expect([yielded, result.to_s]).to eq([[['String', 'String#upcase']], 'Symbol'])
    end

    it 'combines the result for each class for foo on Foo, a constant naming A or B' do
      api_map.map Solargraph::Source.load_string(%(
        class A
          # @return [String]
          def foo; end
        end
        class B
          # @return [Integer]
          def foo; end
        end
        # @type [Class<A>, Class<B>]
        Foo = rand > 0.5 ? A : B
      ), 'test.rb')
      result = concrete('::Foo').call_return_type('foo', api_map) { |_receiver, method_pin| method_pin.typedef_typeset }
      expect(result.to_s).to eq('String | Integer')
    end

    it 'answers undefined without yielding when a concrete type does not resolve the method' do
      expect(concrete('::String').call_return_type('frobnicate', api_map) { raise 'yielded' }).to be_undefined
    end

    it 'combines the result for each member of a union' do
      result = union(concrete('::String'), concrete('::Integer')).call_return_type('to_s', api_map) { |receiver, _| receiver }
      expect(result.to_s).to eq('String | Integer')
    end

    it 'keeps the order of the result from a lone type' do
      result = union(concrete('::String')).call_return_type('to_s', api_map) { union(concrete('nil'), concrete('::String')) }
      expect(result.to_s).to eq('nil | String')
    end

    it 'skips a member that does not resolve the method under loose unions' do
      result = union(concrete('::String'), concrete('::Integer')).call_return_type('upcase', api_map) { |receiver, _| receiver }
      expect(result.to_s).to eq('String')
    end

    it 'answers undefined without yielding when a member does not resolve the method and unions are strict' do
      strict_map = Solargraph::ApiMap.new(loose_unions: false)
      result = union(concrete('::String'), concrete('::Integer')).call_return_type('upcase', strict_map) { raise 'yielded' }
      expect(result).to be_undefined
    end

    it 'looks up the method stack of each member once' do
      type = union(concrete('::String'), concrete('::Integer'))
      type.types.each { |member| allow(member).to receive(:reachable_method_stack).and_call_original }
      type.call_return_type('to_s', api_map) { |receiver, _| receiver }
      expect(type.types).to all(have_received(:reachable_method_stack).once)
    end
  end
end
