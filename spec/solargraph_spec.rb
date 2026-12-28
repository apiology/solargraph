# frozen_string_literal: true

describe Solargraph do
  describe '.cast' do
    it 'returns a value of the given class' do
      expect(described_class.cast('text', String)).to eq('text')
    end

    it 'raises TypeError for a value of another class' do
      expect { described_class.cast(1, String) }.to raise_error(TypeError, 'Expected String, got Integer')
    end
  end
end
