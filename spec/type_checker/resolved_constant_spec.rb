# frozen_string_literal: true

# TypeChecker#resolved_constant? asks each member of a declared return
# type, whichever kind of Type it is, to qualify or name a constant.
describe Solargraph::TypeChecker do
  let(:api_map) do
    source = Solargraph::Source.load_string(%(
      module Outer
        class Foo; end
        Made = Struct.new(:a)
        class Host
          def m; end
        end
      end
    ), 'test.rb')
    Solargraph::ApiMap.new.tap { |map| map.map(source) }
  end

  let(:checker) { described_class.new('test.rb', api_map: api_map, level: :strong) }

  # @param types [Array<String>]
  # @return [Boolean]
  def resolved? *types
    union = Solargraph::Typedef::Typeset.new(types.map { |t| Solargraph::Typedef::Concrete.new(t) })
    host = api_map.get_path_pins('Outer::Host#m').first
    pin = Solargraph::Pin::Method.new(name: 'm', closure: host.closure)
    pin.instance_variable_set(:@return_type, union)
    # force the per-member check that runs when the type does not qualify whole
    allow(pin).to receive(:typify).and_return(Solargraph::ComplexType::UNDEFINED)
    checker.send(:resolved_constant?, pin)
  end

  it 'accepts a Typedef union whose members qualify or name constants' do
    expect(resolved?('Foo', 'Made', 'nil')).to be(true)
  end

  it 'rejects a Typedef union with a member that names nothing' do
    expect(resolved?('Foo', 'Missing')).to be(false)
  end
end
