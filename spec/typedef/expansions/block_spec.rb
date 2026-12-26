# frozen_string_literal: true

describe Solargraph::Typedef::Expansions::Block do
  it 'treats the receiver type as undefined when its file is not mapped' do
    api_map = Solargraph::ApiMap.new
    node = Solargraph::Parser.parse('foo.map { |x| x }')
    location = Solargraph::Location.new('unmapped.rb', Solargraph::Range.from_to(0, 0, 0, 17))
    block = Solargraph::Pin::Block.new(receiver: node.children.first, node: node, location: location,
                                       closure: Solargraph::Pin::ROOT_PIN)
    param = Solargraph::Pin::Parameter.new(name: 'x', closure: block, location: location)
    expansion = described_class.new(api_map, param, block)
    expect(expansion.send(:receiver_type)).to be_undefined
  end
end
