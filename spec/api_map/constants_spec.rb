# frozen_string_literal: true

describe Solargraph::ApiMap::Constants do
  describe '#resolve' do
    it 'returns an absolute constant for a relative constant' do
      source_map = Solargraph::SourceMap.load_string(%(
        module Foo
          module Bar
            Baz = 'baz'
          end
          module Quuz
            include Bar
          end
        end
      ), 'test.rb')
      store = Solargraph::ApiMap::Store.new(source_map.pins)
      constants = described_class.new(store)
      pin = source_map.first_pin('Foo::Quuz')
      resolved = constants.resolve('Bar', pin.gates)
      expect(resolved).to eq('Foo::Bar')
    end

    it 'resolves constants in includes' do
      code = %(
        module A
          module Parser
            module C
              # @return [String]
              def baz; "abc"; end
            end

            B = C
          end

          class Foo
            include Parser::B

            # @return [String]
            def bar
              baz
            end
          end
        end)
      checker = Solargraph::TypeChecker.load_string(code, 'test.rb', :strong)
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'resolves straightforward mixins' do
      source_map = Solargraph::SourceMap.load_string(%(
        module Bar
          Baz = 'baz'
        end

        class Foo
          include Bar
        end
      ), 'test.rb')

      store = Solargraph::ApiMap::Store.new(source_map.pins)
      constants = described_class.new(store)
      pin = source_map.first_pin('Foo')
      resolved = constants.resolve('Baz', pin.gates)
      expect(resolved).to eq('Bar::Baz')
    end

    it 'resolves mixin living under same namespace' do
      source_map = Solargraph::SourceMap.load_string(%(
        class Foo
          module Bar
            Baz = 'baz'
          end

          include Bar
        end
      ), 'test.rb')

      store = Solargraph::ApiMap::Store.new(source_map.pins)
      constants = described_class.new(store)
      pin = source_map.first_pin('Foo')
      resolved = constants.resolve('Baz', pin.gates)
      expect(resolved).to eq('Foo::Bar::Baz')
    end

    it 'returns namespaces for nested namespaces' do
      source_map = Solargraph::SourceMap.load_string(%(
        module Foo
          module Bar
            module Baz; end
          end
        end
      ), 'test.rb')
      store = Solargraph::ApiMap::Store.new(source_map.pins)
      constants = described_class.new(store)
      resolved = constants.resolve('Foo::Bar::Baz')
      expect(resolved).to eq('Foo::Bar::Baz')
    end

    it 'resolves remote constants' do
      source_map = Solargraph::SourceMap.load_string(%(
        module Module1
          class Foo
          end
        end

        module Module2
          include Module1
          Thing = Foo
        end

        module Module3
          include Module2
        end

        module Module4
          include Module3
          x = Thing.new
        end
      ), 'test.rb')
      store = Solargraph::ApiMap::Store.new(source_map.pins)
      constants = described_class.new(store)
      constant = constants.resolve('Thing', 'Module4')
      expect(constant).to eq('Module2::Thing')
    end
  end

  describe '#dereference' do
    it 'returns fully qualified namespaces for includes' do
      source_map = Solargraph::SourceMap.load_string(%(
        module Foo
          module Bar
            Baz = 'baz'
          end
          module Quuz
            include Bar
          end
        end
      ), 'test.rb')
      store = Solargraph::ApiMap::Store.new(source_map.pins)
      constants = described_class.new(store)
      pin = source_map.pins_by_class(Solargraph::Pin::Reference::Include).first
      resolved = constants.dereference(pin)
      expect(resolved).to eq('Foo::Bar')
    end

    it 'returns fully qualified namespaces for superclasses' do
      source_map = Solargraph::SourceMap.load_string(%(
        class Foo; end
        class Bar < Foo; end
      ), 'test.rb')
      store = Solargraph::ApiMap::Store.new(source_map.pins)
      constants = described_class.new(store)
      pin = source_map.pins_by_class(Solargraph::Pin::Reference::Superclass).first
      resolved = constants.dereference(pin)
      expect(resolved).to eq('Foo')
    end
  end

  describe '#qualify' do
    let(:constants) do
      source_map = Solargraph::SourceMap.load_string(%(
        module Foo
          class Real; end
          ALIAS = Real
          CHAIN = ALIAS
          Klass = Class.new(Real)
          Mod = Module.new
          Called = Real.itself
          LOST = Missing
          NUM = 1
        end
      ), 'test.rb')
      described_class.new(Solargraph::ApiMap::Store.new(source_map.pins + source_map.convention_pins))
    end

    it 'follows an alias to the class it names' do
      expect(constants.qualify('ALIAS', 'Foo')).to eq('Foo::Real')
    end

    it 'follows an alias of an alias' do
      pending 'following more than one alias'
      expect(constants.qualify('CHAIN', 'Foo')).to eq('Foo::Real')
    end

    it 'qualifies a constant assigned from Class.new' do
      expect(constants.qualify('Klass', 'Foo')).to eq('Foo::Klass')
    end

    it 'qualifies a constant assigned from Module.new' do
      pending 'treating Module.new as a module definition'
      expect(constants.qualify('Mod', 'Foo')).to eq('Foo::Mod')
    end

    it 'follows a constant to the class a method call returns' do
      pending 'inferring the class an assigned method call returns'
      expect(constants.qualify('Called', 'Foo')).to eq('Foo::Real')
    end

    it 'is nil for an alias of a constant that does not exist' do
      expect(constants.qualify('LOST', 'Foo')).to be_nil
    end

    it 'is nil for a constant that holds a value' do
      expect(constants.qualify('NUM', 'Foo')).to be_nil
    end

    it 'is nil for a constant with no assignment' do
      foo = Solargraph::Pin::Namespace.new(name: 'Foo', closure: Solargraph::Pin::ROOT_PIN)
      bar = Solargraph::Pin::Constant.new(name: 'BAR', closure: foo)
      constants = described_class.new(Solargraph::ApiMap::Store.new([foo, bar]))
      expect(constants.qualify('BAR', 'Foo')).to be_nil
    end

    it 'is nil for a name that does not exist' do
      expect(constants.qualify('Missing', 'Foo')).to be_nil
    end

    it 'is nil for a union with a name that does not exist' do
      expect(constants.qualify('Real, Missing', 'Foo')).to be_nil
    end
  end

  describe '#collect' do
    it 'finds constants from includes' do
      source_map = Solargraph::SourceMap.load_string(%(
        module Foo
          module Bar
            Baz = 'baz'
          end
          module Quuz
            include Bar
          end
        end
      ), 'test.rb')
      store = Solargraph::ApiMap::Store.new(source_map.pins)
      constants = described_class.new(store)
      collected = constants.collect('Foo::Quuz').map(&:path)
      expect(collected).to eq(['Foo::Bar::Baz'])
    end
  end
end
