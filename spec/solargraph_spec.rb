# frozen_string_literal: true

describe Solargraph do
  describe '.must' do
    it 'returns a value that is set' do
      expect(described_class.must('value') { 'unused' }).to eq('value')
    end

    it 'returns false, which is set' do
      expect(described_class.must(false) { 'unused' }).to be(false)
    end

    it 'raises the message from its block on nil' do
      expect { described_class.must(nil) { 'no value' } }.to raise_error(RuntimeError, 'no value')
    end
  end
end
