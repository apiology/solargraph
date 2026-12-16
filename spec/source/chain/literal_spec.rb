# frozen_string_literal: true

describe Solargraph::Source::Chain::Literal do
  it 'resolves an instance of a literal' do
    literal = described_class.new('String', nil)
    api_map = Solargraph::ApiMap.new
    pin = literal.resolve(api_map, nil, nil).first
    expect(pin.return_type.tag).to eq('String')
  end

  it 'compares its value with literal types, as overload selection does' do
    pending 'https://github.com/castwide/solargraph/pull/1385 - once this passes, have ' \
            'TypeChecker#signature_argument_problems_for check a literal argument with literal_mismatch?'
    expect(described_class.method_defined?(:literal_mismatch?)).to be(true)
  end
end
