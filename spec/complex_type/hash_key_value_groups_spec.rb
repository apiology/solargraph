# frozen_string_literal: true

# YARD's hash syntax: https://github.com/lsegal/yard/blob/main/docs/Tags.md
describe Solargraph::ComplexType, '.parse with YARD hash key/value groups' do
  it 'reads ;-separated groups as one Hash of their keys and values' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expect(described_class.parse('Hash{:name => String; :age => Integer}').tags)
      .to eq('Hash{:name, :age => String, Integer}')
  end

  it 'reads groups without the Hash prefix' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expect(described_class.parse('{:name => String; :age => Integer}').tags)
      .to eq('Hash{:name, :age => String, Integer}')
  end

  it 'reads keys sharing a value' do
    expect(described_class.parse('Hash{:name, :title => String}').tags).to eq('Hash{:name, :title => String}')
  end

  it 'reads groups nested in a value' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expect(described_class.parse('Hash{:user => Hash{:name => String; :age => Integer}}').tags)
      .to eq('Hash{:user => Hash{:name, :age => String, Integer}}')
  end

  it 'rejects a second key after a value without a ;, as YARD does' do
    expect { described_class.parse('Hash{:user => Hash{:name => String, :age => Integer}}') }
      .to raise_error(Solargraph::ComplexTypeError)
  end

  it 'reads string literal keys' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expect(described_class.parse(%(Hash{'id' => Integer; "name" => String})).tags)
      .to eq(%(Hash{'id', "name" => Integer, String}))
  end

  it 'reads literal keys of every kind: symbols, strings, integers, true and false' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expect(described_class.parse('Hash{:a => String; "b" => Integer; 1 => Symbol; true => Float; false => nil}').tags)
      .to eq('Hash{:a, "b", 1, true, false => String, Integer, Symbol, Float, nil}')
  end

  it 'rejects groups with class keys, which could match a literal key in another group' do
    expect { described_class.parse('Hash{Symbol => String; String => Integer}') }
      .to raise_error(Solargraph::ComplexTypeError, /only literal keys/)
  end

  it 'rejects groups with a nil key, which RBS does not accept as a record key' do
    expect { described_class.parse('Hash{nil => String; :a => Integer}') }
      .to raise_error(Solargraph::ComplexTypeError, /only literal keys/)
  end

  it 'rejects groups with a class key alongside a literal key' do
    expect { described_class.parse('Hash{Integer => String; "abc" => Integer}') }
      .to raise_error(Solargraph::ComplexTypeError, /only literal keys/)
  end

  it 'rejects groups with class keys sharing a value alongside a literal key' do
    expect { described_class.parse('Hash{Integer, String => Integer; "foo" => String}') }
      .to raise_error(Solargraph::ComplexTypeError, /only literal keys/)
  end

  it 'reads a single group with class keys' do
    expect(described_class.parse('Hash{Integer => String}, Hash{Symbol, String => Integer}').tags)
      .to eq('Hash{Integer => String}, Hash{Symbol, String => Integer}')
  end

  it 'reads groups of symbol and string literal keys together' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expect(described_class.parse('Hash{:a => String; "b" => Integer}').tags).to eq('Hash{:a, "b" => String, Integer}')
  end

  it 'rejects groups listing a key twice, which would give it two types' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expect { described_class.parse('Hash{:a => String; :a => Integer}') }
      .to raise_error(Solargraph::ComplexTypeError, /more than once/)
  end

  it 'rejects groups listing a string key twice with different quotes' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expect { described_class.parse(%(Hash{'a' => String; "a" => Integer})) }
      .to raise_error(Solargraph::ComplexTypeError, /more than once/)
  end

  it 'rejects a group with no =>' do
    expect { described_class.parse('Hash{:name => String; Integer}') }.to raise_error(Solargraph::ComplexTypeError)
  end

  it 'leaves a single class-keyed group as it was' do
    expect(described_class.parse('Hash{Array<String> => Integer}, {String => Integer}').to_rbs)
      .to eq('(Hash[Array[String], Integer] | Hash[String, Integer])')
  end

  it 'accepts a Hash missing one of the keys' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expected = described_class.parse('Hash{:name => String; :age => Integer}')
    expect(described_class.parse('Hash{:name => String}').conforms_to?(Solargraph::ApiMap.new, expected, :method_call))
      .to be(true)
  end

  it 'rejects a Hash with a key the type does not list' do
    pending 'https://github.com/castwide/solargraph/pull/1451'
    expected = described_class.parse('Hash{:name => String; :port => Integer}')
    inferred = described_class.parse('Hash{:name => String; :port => Integer; :extra => Boolean}')
    expect(inferred.conforms_to?(Solargraph::ApiMap.new, expected, :method_call)).to be(false)
  end

  context 'with the Record type' do
    before do
      pending 'https://github.com/castwide/solargraph/pull/1244 ' \
              'https://github.com/castwide/solargraph/pull/1451'
    end

    let(:record_class) { Solargraph::ComplexType::UniqueType::Record }

    it 'reads literal keys as a Record whose keys are all optional' do
      fields = { name: described_class.parse('String'), age: described_class.parse('Integer') }
      expect(described_class.parse('Hash{:name => String; :age => Integer}').items)
        .to eq([record_class.new(fields, %i[name age], written_as_hash: true)])
    end

    it 'reads string literal keys as a Record whose keys are all optional' do
      expect(described_class.parse("Hash{'id' => Integer}").items)
        .to eq([record_class.new({ 'id' => described_class.parse('Integer') }, ['id'], written_as_hash: true)])
    end

    it 'prints a literal-keyed Hash as an RBS record of optional keys' do
      expect(described_class.parse('Hash{:name, :title => String; :age => Integer}').to_rbs)
        .to eq('{ ?name: String, ?title: String, ?age: Integer }')
    end
  end
end
