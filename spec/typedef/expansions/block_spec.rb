# frozen_string_literal: true

describe Solargraph::Typedef::Expansions::Block do
  it 'expands a block parameter whose receiver cannot be chained' do
    source = Solargraph::Source.load_string("[1, 2].each { |v| v }\n", 'test.rb')
    api_map = Solargraph::ApiMap.new.map(source)
    mapped = api_map.source_map('test.rb').pins.grep(Solargraph::Pin::Block).first
    unchainable = Parser::AST::Node.new(:send, [Parser::AST::Node.new(:send, ['x', :y]), :each])
    block = Solargraph::Pin::Block.new(receiver: unchainable, node: mapped.node, location: mapped.location,
                                       closure: mapped.closure, args: mapped.parameters)
    param = Solargraph::Pin::Parameter.new(name: 'v', closure: block, location: mapped.location)
    expect { described_class.expand(api_map, param, block) }.not_to raise_error
  end
end
