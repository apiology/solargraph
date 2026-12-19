# frozen_string_literal: true

describe Solargraph::Source::Chain::Hash do
  let(:api_map) { Solargraph::ApiMap.new }

  # The value types of the hash literal in +code+, by key
  def literal_fields code
    link = Solargraph::Parser.chain(Solargraph::Parser.parse(code, 'test.rb', 0)).links.last
    link.literal_fields(api_map, Solargraph::Pin::ROOT_PIN, [])&.transform_values(&:tags)
  end

  it 'types the value of each key RBS accepts in a record' do
    expect(literal_fields(%({ name: 'web', 'id' => 1, 2 => :two, true => 'yes', false => 1.5 })))
      .to eq({ name: 'String', 'id' => 'Integer', 2 => 'Symbol', true => 'String', false => 'Float' })
  end

  it 'has no fields when a key is not a literal value' do
    expect(literal_fields(%q({ name: 'web', "id#{1}" => 1 }))).to be_nil
  end

  it 'has no fields when another hash is splatted in' do
    expect(literal_fields(%({ name: 'web', **other }))).to be_nil
  end
end
