# frozen_string_literal: true

describe Solargraph::ComplexType::UniqueType do
  describe '#any?' do
    let(:type) { described_class.parse('String') }

    it 'yields one and only one type, itself' do
      types_encountered = []
      type.any? { |t| types_encountered << t }
      expect(types_encountered).to eq([type])
    end
  end

  describe '#qualify' do
    it 'leaves nil unqualified' do
      api_map = Solargraph::ApiMap.new
      expect(described_class.parse('nil').qualify(api_map).to_s).to eq('nil')
    end
  end
end
