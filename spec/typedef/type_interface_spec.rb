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

  describe '#combine_via' do
    # Keeps a pair whose sides read the same, and unions any other pair
    def combine left, right
      left.combine_via(right) { |mine, theirs| mine.to_s == theirs.to_s ? mine : union(mine, theirs) }
    end

    it 'pairs a concrete type with the whole of the other' do
      type = concrete('A')
      other = union(concrete('B'), concrete('C'))
      expect(type.combine_via(other) { |mine, theirs| [mine, theirs] }).to eq([type, other])
    end

    it 'matches the members both unions carry whatever order they appear in' do
      result = combine(union(concrete('A'), concrete('B')), union(concrete('B'), concrete('A')))
      expect(result.to_s).to eq('A | B')
    end

    it 'zips up the members left over once the shared ones are matched' do
      result = combine(union(concrete('A'), concrete('C')), union(concrete('D'), concrete('A')))
      expect(result.to_s).to eq('A | C | D')
    end

    it 'hands the whole remainder of the longer side to the last member of the shorter' do
      result = combine(union(concrete('A'), concrete('B'), concrete('C')), union(concrete('A'), concrete('D')))
      expect(result.to_s).to eq('A | B | C | D')
    end

    it 'sets a lone concrete type against the whole union' do
      expect(combine(union(concrete('A'), concrete('B')), concrete('A')).to_s).to eq('A | B')
    end

    it 'gathers a lone member on either side into one pair' do
      expect(combine(union(concrete('A')), concrete('A')).to_s).to eq('A')
    end
  end

  describe '#self_for' do
    it 'gives self for a concrete type naming the enclosing class' do
      expect(concrete('::Foo').self_for('::Foo').to_s).to eq('self')
    end

    it 'leaves a concrete type naming another class as it is' do
      type = concrete('::Bar')
      expect(type.self_for('::Foo')).to be(type)
    end

    it 'replaces members of a union naming the enclosing class, keeping order' do
      expect(union(concrete('::Foo'), concrete('nil')).self_for('::Foo').to_s).to eq('self | nil')
    end

    it 'leaves the enclosing class in type parameters' do
      type = union(concrete('::Array', concrete('::Foo')), concrete('nil'))
      expect(type.self_for('::Foo').to_s).to eq('Array[Foo] | nil')
    end
  end
end
