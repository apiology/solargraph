# frozen_string_literal: true

describe Solargraph::ComplexType::UniqueType::HashLiteral do
  let(:api_map) { Solargraph::ApiMap.new }
  let(:fields) { { name: Solargraph::ComplexType.parse('::String') } }
  let(:literal) { described_class.new(Solargraph::ComplexType::UniqueType.new('Hash', rooted: true), fields) }

  it 'renders as the Hash type the literal infers' do
    expect(literal.rooted_tags).to eq('::Hash')
  end

  it 'keeps its fields when qualified' do
    expect(literal.qualify(api_map).fields).to eq(fields)
  end

  it 'keeps its fields when self is resolved' do
    expect(literal.self_to_type(Solargraph::ComplexType.parse('::String')).fields).to eq(fields)
  end

  it 'drops its fields when renamed, since it is then no Hash' do
    expect(literal.transform('Array') { |type| type }).not_to be_a(described_class)
  end

  it 'differs from a literal with other fields' do
    other = described_class.new(literal, { name: Solargraph::ComplexType.parse('::Integer') })
    expect(literal).not_to eq(other)
  end

  it 'hashes alike with a literal with the same fields' do
    expect(described_class.new(literal, fields).hash).to eq(literal.hash)
  end
end
