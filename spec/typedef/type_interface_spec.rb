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

  describe '#qualify_names' do
    it 'renames the base of a concrete type, rooted, keeping its params' do
      result = concrete('Array', concrete('Foo')).qualify_names { |name| "Outer::#{name}" }
      expect(result.to_s_for_complex_type).to eq('::Outer::Array<Foo>')
    end

    it 'rebuilds a union from what the block returns for each type in it' do
      result = union(concrete('Foo'), concrete('Bar')).qualify_names { |name| "Outer::#{name}" }
      expect(result.types.map(&:to_s_for_complex_type)).to eq(['::Outer::Foo', '::Outer::Bar'])
    end

    it 'is nil when the block cannot resolve any one type in the union' do
      result = union(concrete('Foo'), concrete('Bar')).qualify_names { |name| name == 'Bar' ? nil : name }
      expect(result).to be_nil
    end

    it 'yields only types that name a constant' do
      names = []
      type = union(concrete('Foo'), concrete('nil'), concrete('_ToS'), concrete('Boolean'))
      type.qualify_names { |name| names.push(name) && name }
      expect(names).to eq(['Foo'])
    end

    it 'is nil for an undefined type in the union' do
      expect(union(concrete('Foo'), Solargraph::Typedef::Concrete::UNDEFINED).qualify_names { |name| name }).to be_nil
    end
  end
end
