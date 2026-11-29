# frozen_string_literal: true

describe Solargraph::ComplexType, '.parse with RBS record syntax' do
  let(:parsed) { described_class.parse('{ name: String, ?port: Integer }') }

  it 'reads as the Hash the record describes' do
    expect(parsed.tags).to eq('Hash{Symbol => String, Integer}')
  end

  it 'reads a record nested in another type' do
    expect(described_class.parse('Array<{ name: String }>, nil').tags).to eq('Array<Hash{Symbol => String}>, nil')
  end

  it 'rejects a record field with no label' do
    expect { described_class.parse('{ name: String, Integer }') }
      .to raise_error(Solargraph::ComplexTypeError)
  end

  it 'leaves Hash{K => V} as a Hash' do
    expect(described_class.parse('Hash{Foo::Bar => Array<String>}').to_rbs).to eq('Hash[Foo::Bar, Array[String]]')
  end

  it 'leaves the {K => V} shorthand as a Hash, literal keys included' do
    expect(described_class.parse('{String => Integer}, {:name => String}').to_rbs)
      .to eq('(Hash[String, Integer] | Hash[:name, String])')
  end

  context 'with the Record type' do
    before { pending 'https://github.com/castwide/solargraph/pull/1244' }

    let(:record_class) { Solargraph::ComplexType::UniqueType::Record }

    it 'parses to the same Record an RBS record translates to' do
      fields = { name: described_class.parse('String'), port: described_class.parse('Integer') }
      expect(parsed.items).to eq([record_class.new(fields, [:port])])
    end

    it 'prints back to the RBS record it was written as' do
      expect(parsed.to_rbs).to eq('{ name: String, ?port: Integer }')
    end

    it 'parses its own RBS back to an equal record' do
      expect(described_class.parse(parsed.to_rbs)).to eq(parsed)
    end
  end
end
