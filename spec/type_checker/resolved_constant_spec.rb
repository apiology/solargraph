# frozen_string_literal: true

# A declared return type resolves only when every type in it does.
describe Solargraph::TypeChecker do
  # @param return_tag [String]
  # @return [Array<String>]
  def problems_for return_tag
    source = Solargraph::Source.load_string(%(
      module Outer
        class Foo; end
        Made = Struct.new(:a)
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
    expect(problems_for('Foo, Made, nil')).not_to include(a_string_starting_with('Unresolved return type'))
  end

  it 'rejects a union with a type whose name does not resolve' do
    expect(problems_for('Foo, Missing')).to include('Unresolved return type Foo, Missing for Outer::Host#m')
  end
end
