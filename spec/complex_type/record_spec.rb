# frozen_string_literal: true

describe 'Solargraph::ComplexType::UniqueType::Record' do
  type_pr = 'https://github.com/castwide/solargraph/pull/1244'
  conformance_pr = 'https://github.com/apiology/solargraph/pull/284'

  before do |example|
    pending [type_pr, *example.metadata[:needs]].join(' ')
  end

  # Loaded inside each example, not when this file loads: its superclass
  # Solargraph::Type exists only once castwide/solargraph#1244 is in.
  let(:described_class) { Solargraph::ComplexType::UniqueType::Record }
  let(:api_map) { Solargraph::ApiMap.new }

  # The record `{ name: String, ?port: Integer }`, or another from +fields+
  def record fields = { name: '::String', port: '::Integer' }, optional_keys = [:port], written_as_hash: false
    types = fields.transform_values { |tag| Solargraph::ComplexType.parse(tag) }
    described_class.new(types, optional_keys, written_as_hash: written_as_hash)
  end

  # The type of a hash literal with +fields+
  def hash_literal fields
    hash_type = Solargraph::ComplexType::UniqueType.new('Hash', rooted: true)
    Solargraph::ComplexType::UniqueType::HashLiteral.new(hash_type,
                                                         fields.transform_values { |tag| Solargraph::ComplexType.parse(tag) })
  end

  def signatures word
    record.method_stack_pins(word, api_map).flat_map(&:signatures).map do |sig|
      [sig.parameters.map { |param| param.return_type.tags }, sig.return_type.tags]
    end
  end

  it 'has its superclass Solargraph::Type defined',
     needs: ['- once this passes, uncomment the Record builders in lib/solargraph/complex_type.rb (parse_hash) ' \
             'and lib/solargraph/rbs_translator.rb (type_to_tag), and once https://github.com/apiology/solargraph/pull/284 ' \
             'is in too, the hash literal type in lib/solargraph/source/chain/hash.rb (resolve)'] do
    expect(defined?(Solargraph::Type)).to eq('constant')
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

  it 'conforms where the Hash it describes is expected', needs: [conformance_pr] do
    expected = Solargraph::ComplexType.parse('::Hash{::Symbol => ::String, ::Integer}')
    expect(record.conforms_to?(api_map, expected, :method_call)).to be(true)
  end

  it 'conforms to a record whose missing field is optional', needs: [conformance_pr] do
    named = record({ name: '::String' }, [])
    expect(named.conforms_to?(api_map, Solargraph::ComplexType.new([record]), :method_call)).to be(true)
  end

  it 'does not conform to a record whose missing field is required', needs: [conformance_pr] do
    named = record({ name: '::String' }, [])
    expected = Solargraph::ComplexType.new([record({ name: '::String', port: '::Integer' }, [])])
    expect(named.conforms_to?(api_map, expected, :method_call)).to be(false)
  end

  it 'does not conform to a record that does not list one of its keys', needs: [conformance_pr] do
    extra = record({ name: '::String', port: '::Integer', host: '::String' }, [])
    expect(extra.conforms_to?(api_map, Solargraph::ComplexType.new([record]), :method_call)).to be(false)
  end

  it 'does not conform to a record whose optional field it has with another type', needs: [conformance_pr] do
    nil_port = record({ name: '::String', port: 'nil' }, [])
    expect(nil_port.conforms_to?(api_map, Solargraph::ComplexType.new([record]), :method_call)).to be(false)
  end

  it 'conforms to a Hash type with its literal keys', needs: [conformance_pr] do
    named = record({ name: '::String' }, [])
    expected = Solargraph::ComplexType.parse('::Hash{:name => ::String}')
    expect(named.conforms_to?(api_map, expected, :method_call)).to be(true)
  end

  it 'conforms to a YARD record that lists its keys',
     needs: [conformance_pr, 'https://github.com/castwide/solargraph/pull/1451'] do
    named = record({ name: '::String' }, [])
    expected = Solargraph::ComplexType.parse('::Hash{:name => ::String; :port => ::Integer}')
    expect(named.conforms_to?(api_map, expected, :method_call)).to be(true)
  end

  it 'is satisfied by a hash literal with each required field and no unlisted key' do
    expect(record.satisfied_by?(hash_literal(name: '::String'), api_map, :return_type)).to be(true)
  end

  it 'is not satisfied by a hash literal without a required field' do
    expected = record({ name: '::String', port: '::Integer' }, [])
    expect(expected.satisfied_by?(hash_literal(name: '::String'), api_map, :return_type)).to be(false)
  end

  it 'is not satisfied by a hash literal with an unlisted key' do
    literal = hash_literal(name: '::String', port: '::Integer', tls: '::Boolean')
    expect(record.satisfied_by?(literal, api_map, :return_type)).to be(false)
  end

  it 'is not satisfied by a hash literal with a field of another type' do
    literal = hash_literal(name: '::String', port: '::Symbol')
    expect(record.satisfied_by?(literal, api_map, :return_type)).to be(false)
  end

  it 'is not conformed to by a Hash type, as Steep rejects it', needs: [conformance_pr] do
    optional_name = Solargraph::ComplexType.new([record({ name: '::String' }, [:name])])
    expect(Solargraph::ComplexType.parse('::Hash{:name => ::String}').conforms_to?(api_map, optional_name, :method_call))
      .to be(false)
  end

  it 'is not conformed to by a subclass of Hash, which is a Hash type', needs: [conformance_pr] do
    source = Solargraph::Source.load_string('class Settings < Hash; end', 'settings.rb')
    api_map.map source
    optional_name = Solargraph::ComplexType.new([record({ name: '::String' }, [:name])])
    settings = Solargraph::ComplexType.parse('::Settings')
    expect(settings.conforms_to?(api_map, optional_name, :method_call, %i[allow_empty_params])).to be(false)
  end

  it 'is not conformed to by a YARD record, which is a Hash type', needs: [conformance_pr] do
    optional_name = record({ name: '::String' }, [:name])
    yard_name = record({ name: '::String' }, [:name], written_as_hash: true)
    expect(yard_name.conforms_to?(api_map, Solargraph::ComplexType.new([optional_name]), :method_call)).to be(false)
  end
end
