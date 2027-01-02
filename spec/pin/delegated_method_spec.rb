# frozen_string_literal: true

require 'pry'

describe Solargraph::Pin::DelegatedMethod do
  it 'can be constructed from a Method pin' do
    method_pin = Solargraph::Pin::Method.new(comments: '@return [Hash{String => String}]')

    delegation_pin = described_class.new(method: method_pin, scope: :instance)
    expect(delegation_pin.return_type.to_s).to eq('Hash{String => String}')
  end

  it 'can be constructed from a receiver source and method name' do
    api_map = Solargraph::ApiMap.new
    source = Solargraph::Source.load_string(%(
      class Class1
        # @return [String]
        def name; end
      end

      class Class2
        # @return [Class1]
        def collaborator; end
      end
    ))
    api_map.map source

    class2 = api_map.get_path_pins('Class2').first

    chain = Solargraph::Source::Chain.new([Solargraph::Source::Chain::Call.new('collaborator', nil)])
    pin = described_class.new(
      closure: class2,
      scope: :instance,
      name: 'name',
      receiver: chain
    )

    pin.probe(api_map)

    expect(pin.return_type.to_s).to eq('String')
  end

  it 'combines what each member of a union receiver returns' do
    api_map = Solargraph::ApiMap.new
    source = Solargraph::Source.load_string(%(
      class Class1
        # @return [String]
        def name; end
      end

      class Class3
        # @return [Integer]
        def name; end
      end

      class Class2
        # @return [Class1, Class3]
        def collaborator; end
      end
    ))
    api_map.map source

    class2 = api_map.get_path_pins('Class2').first

    chain = Solargraph::Source::Chain.new([Solargraph::Source::Chain::Call.new('collaborator', nil)])
    pin = described_class.new(
      closure: class2,
      scope: :instance,
      name: 'name',
      receiver: chain
    )

    expect(pin.typify(api_map).to_s).to eq('String, Integer')
  end

  it 'probes a union receiver member that does not document its return type' do
    api_map = Solargraph::ApiMap.new
    source = Solargraph::Source.load_string(%(
      class Class1
        # @return [String]
        def name; end
      end

      class Class3
        def name
          123
        end
      end

      class Class2
        # @return [Class1, Class3]
        def collaborator; end
      end
    ))
    api_map.map source

    class2 = api_map.get_path_pins('Class2').first

    chain = Solargraph::Source::Chain.new([Solargraph::Source::Chain::Call.new('collaborator', nil)])
    pin = described_class.new(
      closure: class2,
      scope: :instance,
      name: 'name',
      receiver: chain
    )

    expect(pin.probe(api_map).to_s).to eq('String, Integer')
  end

  it 'combines the return types of a union receiver in its return type' do
    api_map = Solargraph::ApiMap.new
    source = Solargraph::Source.load_string(%(
      class Class1
        # @return [String]
        def name; end
      end

      class Class3
        # @return [Integer]
        def name; end
      end

      class Class2
        # @return [Class1, Class3]
        def collaborator; end
      end
    ))
    api_map.map source

    class2 = api_map.get_path_pins('Class2').first

    chain = Solargraph::Source::Chain.new([Solargraph::Source::Chain::Call.new('collaborator', nil)])
    pin = described_class.new(
      closure: class2,
      scope: :instance,
      name: 'name',
      receiver: chain
    )
    pin.typify(api_map)

    expect(pin.return_type.to_s).to eq('String, Integer')
  end

  context 'with a Forwardable delegator' do
    # @param receiver_tag [String, nil] the delegation target's @return tag
    # @return [Solargraph::ApiMap]
    def delegating_api_map receiver_tag
      tag = receiver_tag ? "# @return [#{receiver_tag}]" : ''
      source = Solargraph::Source.load_string(%(
        class Foo
          # @return [String]
          def name; end
        end

        class Bar
          # @return [Integer]
          def name; end
        end

        class Holder
          extend Forwardable

          #{tag}
          def thing; end

          def_delegators :thing, :name
        end
      ), 'test.rb')
      Solargraph::ApiMap.new.map(source)
    end

    # @param api_map [Solargraph::ApiMap]
    # @return [Solargraph::Pin::DelegatedMethod]
    def delegate api_map
      api_map.get_method_stack('Holder', 'name').first
    end

    it 'realizes as the definition on a single receiver type' do
      api_map = delegating_api_map('Foo')

      expect(delegate(api_map).realize(api_map).path).to eq('Foo#name')
    end

    it 'infers what the definition on a single receiver type returns' do
      api_map = delegating_api_map('Foo')

      expect(delegate(api_map).infer(api_map).to_s).to eq('String')
    end

    it 'realizes as itself on a union receiver' do
      api_map = delegating_api_map('Foo, Bar')
      pin = delegate(api_map)

      expect(pin.realize(api_map)).to equal(pin)
    end

    it 'infers what the definitions on a union receiver return' do
      api_map = delegating_api_map('Foo, Bar')

      expect(delegate(api_map).infer(api_map).to_s).to eq('String, Integer')
    end

    it 'realizes as itself when the receiver does not resolve' do
      api_map = delegating_api_map(nil)
      pin = delegate(api_map)

      expect(pin.realize(api_map)).to equal(pin)
    end

    it 'infers an undefined type when the receiver does not resolve' do
      api_map = delegating_api_map(nil)

      expect(delegate(api_map).infer(api_map)).to be_undefined
    end
  end
end
