# frozen_string_literal: true

# What each variable in `a, b = value` gets, by the type of value.
describe Solargraph::ComplexType do
  describe '#destructured_type' do
    # @param value_type [String]
    # @param preamble [String] code to put before the assignment
    # @return [Array(String, String)] the inferred types of a and b
    def destructure value_type, preamble = ''
      code = "#{preamble}\n# @type [#{value_type}]\nvalue = nil\na, b = value\na\nb\n"
      api_map = Solargraph::ApiMap.new.map(Solargraph::Source.load_string(code, 'test.rb'))
      last = code.lines.length
      [api_map.clip_at('test.rb', [last - 2, 0]).infer.to_s, api_map.clip_at('test.rb', [last - 1, 0]).infer.to_s]
    end

    it 'splats an array into its elements' do
      expect(destructure('Array<Symbol>')).to eq(%w[Symbol Symbol])
    end

    it 'gives undefined for an array with no element type' do
      expect(destructure('Array')).to eq(%w[undefined undefined])
    end

    it 'gives a value without to_ary to the first variable' do
      expect(destructure('String')).to eq(%w[String nil])
    end

    it 'gives nil to every variable from nil' do
      expect(destructure('nil')).to eq(%w[nil nil])
    end

    it 'splats through a to_ary method' do
      preamble = "class Pair\n  # @return [Array<Symbol>]\n  def to_ary; end\nend"
      types = destructure('Pair', preamble)
      expect(types).to eq(%w[Symbol Symbol])
    end

    it 'destructures each member of a union' do
      expect(destructure('String, Array<Symbol>')).to eq(['String, Symbol', 'nil, Symbol'])
    end

    it 'gives each position its tuple element' do
      pending 'https://github.com/castwide/solargraph/pull/1461'
      expect(destructure('Array(String, Integer)')).to eq(%w[String Integer])
    end
  end
end
