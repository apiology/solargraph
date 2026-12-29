# frozen_string_literal: true

# A declared return type resolves only when every type in it does.
describe Solargraph::TypeChecker do
  # @param return_tag [String]
  # @return [Array<String>]
  def problems_for return_tag
    source = Solargraph::Source.load_string(%(
      module Outer
        class Foo; end
        Made = Class.new
        class Host
          # @return [#{return_tag}]
          def m; end
        end
      end
    ), 'test.rb')
    api_map = Solargraph::ApiMap.new.map(source)
    described_class.new('test.rb', api_map: api_map, level: :strong).problems.map(&:message)
  end

  it 'accepts a union whose types qualify or name constants' do
    expect(problems_for('Foo, Made, nil')).to be_empty
  end

  it 'rejects a union with a type whose name does not resolve' do
    expect(problems_for('Foo, Missing')).to eq(['Unresolved return type Foo, Missing for Outer::Host#m'])
  end
end
