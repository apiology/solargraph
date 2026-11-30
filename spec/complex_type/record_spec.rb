# frozen_string_literal: true

describe 'Solargraph::ComplexType::UniqueType::Record' do
  # Record is written against the Solargraph::Type contract and the
  # reduced type interface, and RBS records reach it only once those land.
  before do
    pending 'https://github.com/castwide/solargraph/pull/1244 ' \
            'https://github.com/castwide/solargraph/pull/1104'
  end

  # Loaded inside each example, not when this file loads: its superclass
  # Solargraph::Type exists only once castwide/solargraph#1244 is in.
  let(:described_class) { Solargraph::ComplexType::UniqueType::Record }
  let(:api_map) { Solargraph::ApiMap.new }

  # The record `{ name: String, ?port: Integer }`, or another from +fields+
  def record fields = { name: '::String', port: '::Integer' }, optional_keys = [:port], yard: false
    types = fields.transform_values { |tag| Solargraph::ComplexType.parse(tag) }
    described_class.new(types, optional_keys, yard: yard)
  end

  def signatures word
    record.method_stack_pins(word, api_map).flat_map(&:signatures).map do |sig|
      [sig.parameters.map { |param| param.return_type.tags }, sig.return_type.tags]
    end
  end

  it 'renders its tags as a YARD record, since YARD cannot mark a key optional' do
    expect(record.tags).to eq('Hash{:name => String; :port => Integer}')
  end

  it 'renders its rooted tags as a YARD record' do
    expect(record.rooted_tags).to eq('::Hash{:name => ::String; :port => ::Integer}')
  end

  it 'prints itself back to RBS with optional fields marked' do
    expect(record.to_rbs).to eq('{ name: ::String, ?port: ::Integer }')
  end

  it 'prints string keys back to RBS as string keys' do
    expect(record({ 'id' => '::Integer' }, []).to_rbs).to eq("{ 'id' => ::Integer }")
  end

  it 'reads each field through its own literal-keyed [] overload, and an unlisted key as nil' do
    expect(signatures('[]')).to eq([[[':name'], 'String'], [[':port'], 'Integer, nil'], [['undefined'], 'nil']])
  end

  it 'fetches each field by its own type, and an unlisted key as bot or the default' do
    expect(signatures('fetch')).to eq(
      [
        [[':name'], 'String'], [[':name', 'generic<T>'], 'String'],
        [[':port'], 'Integer'], [[':port', 'generic<T>'], 'Integer, generic<T>'],
        [['undefined'], 'bot'], [%w[undefined generic<T>], 'generic<T>']
      ]
    )
  end

  it 'conforms where the Hash it describes is expected' do
    expected = Solargraph::ComplexType.parse('::Hash{::Symbol => ::String, ::Integer}')
    expect(record.conforms_to?(api_map, expected, :method_call)).to be(true)
  end

  it 'conforms to a record whose missing field is optional' do
    named = record({ name: '::String' }, [])
    expect(named.conforms_to?(api_map, Solargraph::ComplexType.new([record]), :method_call)).to be(true)
  end

  it 'does not conform to a record whose missing field is required' do
    named = record({ name: '::String' }, [])
    expected = Solargraph::ComplexType.new([record({ name: '::String', port: '::Integer' }, [])])
    expect(named.conforms_to?(api_map, expected, :method_call)).to be(false)
  end

  it 'does not conform to a record without one of its keys' do
    extra = record({ name: '::String', port: '::Integer', host: '::String' }, [])
    expect(extra.conforms_to?(api_map, Solargraph::ComplexType.new([record]), :method_call)).to be(false)
  end

  it 'does not conform to a record whose optional field it has with another type' do
    nil_port = record({ name: '::String', port: 'nil' }, [])
    expect(nil_port.conforms_to?(api_map, Solargraph::ComplexType.new([record]), :method_call)).to be(false)
  end

  it 'conforms to a Hash type with its literal keys' do
    named = record({ name: '::String' }, [])
    expected = Solargraph::ComplexType.parse('::Hash{:name => ::String}')
    expect(named.conforms_to?(api_map, expected, :method_call)).to be(true)
  end

  it 'conforms to a YARD record that lists its keys' do
    named = record({ name: '::String' }, [])
    expected = Solargraph::ComplexType.parse('::Hash{:name => ::String; :port => ::Integer}')
    expect(named.conforms_to?(api_map, expected, :method_call)).to be(true)
  end

  it 'is not conformed to by a Hash type, as Steep rejects it' do
    optional_name = Solargraph::ComplexType.new([record({ name: '::String' }, [:name])])
    expect(Solargraph::ComplexType.parse('::Hash{:name => ::String}').conforms_to?(api_map, optional_name, :method_call))
      .to be(false)
  end

  it 'is not conformed to by a YARD record, which is a Hash type' do
    optional_name = record({ name: '::String' }, [:name])
    yard_name = record({ name: '::String' }, [:name], yard: true)
    expect(yard_name.conforms_to?(api_map, Solargraph::ComplexType.new([optional_name]), :method_call)).to be(false)
  end
end
