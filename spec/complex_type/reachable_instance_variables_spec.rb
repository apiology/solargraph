# frozen_string_literal: true

describe Solargraph::ComplexType do
  describe '#reachable_instance_variables' do
    let(:api_map) do
      Solargraph::ApiMap.new.map(Solargraph::Source.load_string(%(
        class Base
          def init
            @x = 1
          end
        end
        class Sub < Base; end
        class Other
          def init
            @x = 'one'
          end
        end
      ), 'test.rb'))
    end

    it 'lists once a variable that both Sub and Base see' do
      ivars = described_class.parse('::Sub', '::Base').reachable_instance_variables(api_map, '@x')
      expect(ivars.map { |ivar| ivar.location.range.start.line }).to eq([3])
    end

    it 'lists both variables named @x when Base and Other each define one' do
      ivars = described_class.parse('::Base', '::Other').reachable_instance_variables(api_map, '@x')
      expect(ivars.map { |ivar| ivar.location.range.start.line }).to eq([3, 9])
    end
  end
end
