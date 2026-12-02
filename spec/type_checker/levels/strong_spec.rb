# frozen_string_literal: true

describe Solargraph::TypeChecker do
  context 'with level set to strong' do
    def type_checker code
      Solargraph::TypeChecker.load_string(code, 'test.rb', :strong)
    end

    it 'accepts a nil argument for a parameter declared nilable' do
      checker = type_checker(%(
        # @param source [String, nil]
        # @return [void]
        def attach(source); end

        attach nil
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'removes nil from a nilable hash value after a nil guard' do
      checker = type_checker(%(
        class Foo
          # @param map [Hash{String => String, nil}]
          # @return [String]
          def bar map
            v = map['a']
            return '' unless v
            v
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'requires strict return tags for attributes when nil is involved' do
      checker = type_checker(%(
        class Foo
          # @param bar [String, nil]
          def initialize(bar = nil)
            @bar = bar
          end

          # The tag is [String] but @bar can be nil per the constructor
          #
          # @return [String]
          attr_reader :bar
        end
      ))
      expect(checker.problems).to be_one
      expect(checker.problems.first.message).to include('does not match inferred type')
    end

    it 'reads a destructured declared tuple element by position' do
      checker = type_checker(%(
        class Foo; end
        class Bar; end

        class Holder
          # @return [Array(Foo, Bar)]
          def pair
            [Foo.new, Bar.new]
          end

          # @return [Bar]
          def second
            _h, sel = pair
            sel
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does not narrow a case/in subject to a value constant' do
      checker = type_checker(%(
        class Foo
          PATTERN = /abc/

          # @param i [Integer]
          # @return [void]
          def takes_int i; end

          # @param x [String, Integer]
          # @return [void]
          def check x
            case x
            in PATTERN
              takes_int(x)
            end
          end
        end
      ))
      expect(checker.problems.map(&:message))
        .to eq(['Wrong argument type for Foo#takes_int: i expected Integer, received String, Integer'])
    end

    it 'types a capture of a value constant pattern as the subject' do
      checker = type_checker(%(
        class Foo
          PATTERN = /abc/

          # @param i [Integer]
          # @return [void]
          def takes_int i; end

          # @param x [String, Integer]
          # @return [void]
          def check x
            case x
            in PATTERN => f
              takes_int(f)
            end
          end
        end
      ))
      expect(checker.problems.map(&:message))
        .to eq(['Wrong argument type for Foo#takes_int: i expected Integer, received String, Integer'])
    end

    it 'does not narrow a case/in subject to an inherited value constant' do
      checker = type_checker(%(
        class Base
          PAT = /abc/
        end

        class Sub < Base
          # @param i [Integer]
          # @return [void]
          def takes_int i; end

          # @param x [String, Integer]
          # @return [void]
          def check x
            case x
            in PAT
              takes_int(x)
            end
          end
        end
      ))
      expect(checker.problems.map(&:message))
        .to eq(['Wrong argument type for Sub#takes_int: i expected Integer, received String, Integer'])
    end

    it 'accepts a capture of a qualified value constant pattern' do
      checker = type_checker(%(
        class Foo
          # @param x [Float, String]
          # @return [void]
          def check x
            case x
            in Float::INFINITY => f
              f
            end
          end
        end
      ))
      expect(checker.problems.map(&:message)).not_to include(a_string_including('Unresolved type'))
    end

    it 'does not flag attributes whose declared type already allows nil' do
      checker = type_checker(%(
        class Foo
          # @param bar [String, nil]
          def initialize(bar = nil)
            @bar = bar
          end

          # @return [String, nil]
          attr_reader :bar
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'requires strict return tags when nil is involved and used second in a ternary' do
      checker = type_checker(%(
        class Foo
          # The tag is [String] but the inference is [String, nil]
          #
          # @return [String]
          def bar
            false ? 'bar' : nil
          end
        end
      ))
      expect(checker.problems).to be_one
      expect(checker.problems.first.message).to include('does not match inferred type')
    end

    it 'requires strict return tags when nil is involved and used first in a ternary' do
      checker = type_checker(%(
        class Foo
          # The tag is [String] but the inference is [String, nil]
          #
          # @return [String]
          def bar
            true ? nil : 'bar'
          end
        end
      ))
      expect(checker.problems).to be_one
      expect(checker.problems.first.message).to include('does not match inferred type')
    end

    it 'understands self type when passed as parameter' do
      checker = type_checker(%(
        class Location
          # @return [String]
          attr_reader :filename

          # @param other [self]
          # @return [-1, 0, 1, nil]
          def <=>(other)
            return nil unless other.is_a?(Location)

            filename <=> other.filename
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does not misunderstand types during flow sensitive typing' do
      checker = type_checker(%(
        class A
          # @param b [Hash{String => String}]
          # @return [void]
          def a b
            c = b["123"]
            return if c.nil?
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does not leak an unbound generic from an unmatched Hash#fetch overload' do
      checker = type_checker(%(
        class A
          # @param b [Hash{String => Integer}]
          # @return [Integer]
          def a b
            b.fetch('x')
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'infers nil as part of Hash#[] on a plainly-typed Hash' do
      checker = type_checker(%(
        class A
          # @param b [Hash{String => Integer}]
          # @return [Integer, nil]
          def a b
            b['x']
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'respects pin visibility in if/nil? pattern' do
      checker = type_checker(%(
        class Foo
          # Get the namespace's type (Class or Module).
          #
          # @param bar [Symbol, nil]
          # @return [Symbol, Integer]
          def foo bar
            return 123 if bar.nil?
            bar
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'respects || overriding nilable types' do
      checker = type_checker(%(
        # @return [String]
        def global_config_path
          ENV['SOLARGRAPH_GLOBAL_CONFIG'] ||
              File.join(Dir.home, '.config', 'solargraph', 'config.yml')
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does not leak nil from an earlier &. into an unrelated later call in the same chain' do
      checker = type_checker(%(
        class Repro
          # @param x [String, nil]
          # @return [Boolean]
          def process(x)
            x&.to_s == '1'
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'still flags a chain ending in a safe navigation call as nullable' do
      checker = type_checker(%(
        class Repro
          # @param x [String, nil]
          # @return [String]
          def process(x)
            x&.to_s
          end
        end
      ))
      expect(checker.problems.map(&:message)).not_to be_empty
    end

    it 'still flags nil leaking through a self-returning call after an earlier &.' do
      checker = type_checker(%(
        class Repro
          # @param x [String, nil]
          # @return [String]
          def process(x)
            x&.to_s.itself
          end
        end
      ))
      expect(checker.problems.map(&:message)).not_to be_empty
    end

    it 'does not flag a call after &. whose result on NilClass is a fixed non-nil type' do
      checker = type_checker(%(
        class Repro
          # @param x [String, nil]
          # @return [Integer]
          def process(x)
            x&.to_s.to_i
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'is able to probe type over an assignment' do
      checker = type_checker(%(
        # @return [String]
        def global_config_path
          out = 'foo'
          out
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'respects pin visibility in if/foo pattern' do
      checker = type_checker(%(
        class Foo
          # Get the namespace's type (Class or Module).
          #
          # @param bar [Symbol, nil]
          # @return [Symbol, Integer]
          def foo bar
            baz = bar
            return baz if baz
            123
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'handles a flow sensitive typing if correctly' do
      checker = type_checker(%(
        # @param a [String, nil]
        # @return [void]
        def foo a = nil
          b = a
          if b
            b.upcase
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'handles another flow sensitive typing if correctly' do
      checker = type_checker(%(
        class A
          # @param e [String]
          # @param f [String]
          # @return [void]
          def d(e, f:); end

          # @return [void]
          def a
            c = rand ? nil : "foo"
            if c
              d(c, f: c)
            end
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'respects pin visibility' do
      checker = type_checker(%(
        class Foo
          # Get the namespace's type (Class or Module).
          #
          # @param baz [Integer, nil]
          # @return [Integer, nil]
          def foo baz = 123
            return nil if baz.nil?
            baz
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'provides nil checking on calls from parameters without assignments' do
      checker = type_checker(%(
        # @param baz [String, nil]
        #
        # @return [String]
        def quux(baz)
          baz.upcase # ERROR: Unresolved call to upcase on String, nil
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['#quux return type could not be inferred',
                                                     'Unresolved call to upcase on String, nil'])
    end

    it 'reports a safe navigation call that a union member does not support' do
      checker = type_checker(%(
        # @param name [String, Symbol, nil]
        # @return [void]
        def quux(name)
          name&.chomp(':')
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Unresolved call to chomp on String, Symbol'])
    end

    it 'accepts a safe navigation call that every non-nil member supports' do
      checker = type_checker(%(
        # @param name [String, Symbol, nil]
        # @return [String, nil]
        def quux(name)
          name&.to_s
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'checks argument types on safe navigation calls' do
      checker = type_checker(%(
        class Foo
          # @param num [Integer]
          # @return [void]
          def bar(num); end
        end

        # @param foo [Foo, nil]
        # @return [void]
        def quux(foo)
          foo&.bar('one')
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Wrong argument type for Foo#bar: num expected Integer, received String'])
    end

    it 'applies a yieldparam type declared on a block-form @overload' do
      checker = type_checker(%(
        # @overload build
        #   @return [String]
        # @overload build
        #   @yieldparam widget [String]
        #   @return [void]
        def build
          return 'hi' unless block_given?

          yield 'hi'
        end

        build do |w|
          w.upcase
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does not complain on array dereference' do
      checker = type_checker(%(
        # @param idx [Integer] an index
        # @param arr [Array<Integer>] an array of integers
        #
        # @return [void]
        def foo(idx, arr)
          arr[idx]
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'understands local evaluation with ||= removes nil from lhs type' do
      checker = type_checker(%(
        class Foo
          def initialize
            @bar = nil
          end

          # @return [Integer]
          def bar
            @bar ||= 123
          end
        end
      ))

      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'complains on bad @type assignment' do
      checker = type_checker(%(
        # @type [Integer]
        c = Class.new
      ))
      expect(checker.problems.map(&:message))
        .to eq ['Declared type Integer does not match inferred type Class for variable c']
    end

    it 'does not complain on another variant of Class.new' do
      checker = type_checker(%(
        class Class
          # @return [self]
          def self.blah
            new
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does not complain on indirect Class.new', skip: 'hangs in a loop currently' do
      checker = type_checker(%(
        class Foo < Class; end
        Foo.new
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'reports unneeded @sg-ignore tags' do
      checker = type_checker(%(
        class Foo
          # @sg-ignore
          # @return [void]
          def bar; end
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Unneeded @sg-ignore comment'])
    end

    it 'accepts an explicit undefined return tag' do
      checker = type_checker(%(
        class Foo
          # @param attr [Symbol]
          # @return [undefined]
          def bar(attr)
            send(attr)
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'accepts an explicit undefined return tag in a union' do
      checker = type_checker(%(
        class Foo
          # @param attr [Symbol]
          # @return [undefined, nil]
          def bar(attr)
            send(attr)
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'reports a return tag without types as missing' do
      checker = type_checker(%(
        class Foo
          # @return the result
          def bar; end
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Missing @return tag for Foo#bar'])
    end

    it 'reports missing return tags' do
      checker = type_checker(%(
        class Foo
          def bar; end
        end
      ))
      expect(checker.problems).to be_one
      expect(checker.problems.first.message).to include('Missing @return tag')
    end

    it 'strips nil from an or-expression fallback in a conditional branch' do
      checker = type_checker(%(
        class Container
          # @param m [Module, nil]
          # @param expected [Module]
          # @return [Boolean]
          def check(m, expected)
            if m.nil?
              fallback
            else
              m <= expected || fallback
            end
          end

          # @return [Boolean]
          def fallback
            true
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'calls out keyword issues even when required arg count matches' do
      checker = type_checker(%(
        # @param a [String]
        # @param b [String]
        # @return [void]
        def foo(a = 'foo', b:); end

        # @return [void]
        def bar
         foo('baz')
        end
      ))
      expect(checker.problems.map(&:message)).to include('Call to #foo is missing keyword argument b')
    end

    it 'understands complex use of self' do
      checker = type_checker(%(
        class A
          # @param other [self]
          #
          # @return [void]
          def foo other; end

          # @param other [self]
          #
          # @return [void]
          def bar(other); end
        end

        class B < A
          def bar(other)
            foo(other)
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'calls out type issues even when keyword issues are there' do
      pending('fixes to arg vs param checking algorithm')

      checker = type_checker(%(
        # @param a [String]
        # @param b [String]
        # @return [void]
        def foo(a = 'foo', b:); end

        # @return [void]
        def bar
         foo(123)
        end
      ))
      expect(checker.problems.map(&:message))
        .to include('Wrong argument type for #foo: a expected String, received 123')
    end

    it 'calls out keyword issues even when arg type issues are there' do
      checker = type_checker(%(
        # @param a [String]
        # @param b [String]
        # @return [void]
        def foo(a = 'foo', b:); end

        # @return [void]
        def bar
         foo(123)
        end
      ))
      expect(checker.problems.map(&:message)).to include('Call to #foo is missing keyword argument b')
    end

    it 'calls out missing args after a defaulted param' do
      checker = type_checker(%(
        # @param a [String]
        # @param b [String]
        # @return [void]
        def foo(a = 'foo', b); end

        # @return [void]
        def bar
         foo(123)
        end
      ))
      expect(checker.problems.map(&:message)).to include('Not enough arguments to #foo')
    end

    it 'reports missing param tags' do
      checker = type_checker(%(
        class Foo
          # @return [void]
          def bar baz
          end
        end
      ))
      expect(checker.problems).to be_one
      expect(checker.problems.first.message).to include('Missing @param tag')
    end

    it 'reports missing param and return tags on writers when instance variable type not defined' do
      checker = type_checker(%(
        class Foo
          attr_writer :bar
        end
      ))
      expect(checker.problems.map(&:message)).to include('Missing @param tag for value on Foo#bar=')
      expect(checker.problems.map(&:message)).to include('Missing @return tag for Foo#bar=')
    end

    it 'reports missing return tags on readers when instance variable type not defined' do
      checker = type_checker(%(
        class Foo
          attr_reader :bar
        end
      ))
      expect(checker.problems).to be_one
      expect(checker.problems.first.message).to include('Missing @return tag')
    end

    it 'ignores missing return tags on readers when instance variable type not defined' do
      checker = type_checker(%(
        class Foo
          # @param bar [String]
          def initialize(bar)
            @bar = bar
          end

          attr_reader :bar
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'ignores missing param and return tags on writers when instance variable type defined' do
      checker = type_checker(%(

        class Foo
          # @param bar [String]
          def initialize(bar)
            @bar = bar
          end

          attr_writer :bar
        end
        class Bar
          # @param baz [String]
          def initialize(baz)
            @baz = baz
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'reports missing kwoptarg param tags' do
      checker = type_checker(%(
        class Foo
          # @return [void]
          def bar(baz: 0); end
        end
      ))
      expect(checker.problems).to be_one
      expect(checker.problems.first.message).to include('Missing @param tag')
    end

    it 'ignores optional params' do
      checker = type_checker(%(
        class Foo
          # @return [void]
          def bar *args
          end
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'ignores optional keyword params' do
      checker = type_checker(%(
        class Foo
          # @return [void]
          def bar **opts
          end
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'ignores untagged block params' do
      checker = type_checker(%(
        class Foo
          # @return [void]
          def bar &block
          end
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'does not need fully specified container types' do
      checker = type_checker(%(
        class Foo
          # @param foo [Array<String>]
          # @return [void]
          def bar foo: []; end

          # @param bing [Array]
          # @return [void]
          def baz(bing)
            bar(foo: bing)
            generic_values = [1,2,3].map(&:to_s)
            bar(foo: generic_values)
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'treats a parameter type of undefined as not provided' do
      checker = type_checker(%(
        class Foo
          # @param foo [Array<String>]
          # @return [void]
          def bar foo: []; end

          # @param bing [Array<undefind>]
          # @return [void]
          def baz(bing)
            bar(foo: bing)
            generic_values = [1,2,3].map(&:to_s)
            bar(foo: generic_values)
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'ignores generic resolution failure with no generic tag' do
      checker = type_checker(%(
        class Foo
          # @param foo [Class<String>]
          # @return [void]
          def bar foo:; end

          # @param bing [Class<generic<T>>]
          # @return [void]
          def baz(bing)
            bar(foo: bing)
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'ignores undefined resolution failures' do
      checker = type_checker(%(
        class Foo
          # @generic T
          # @param klass [Class<undefined>>]
          # @return [Set<generic<T>>]
          def pins_by_class klass; [].to_set; end
        end
        class Bar
          # @return [Enumerable<Integer>]
          def block_pins
            foo = Foo.new
            foo.pins_by_class(Integer)
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'ignores generic resolution failures from current Solargraph limitation' do
      checker = type_checker(%(
        class Foo
          # @generic T
          # @param klass [Class<generic<T>>]
          # @return [Set<generic<T>>]
          def pins_by_class klass; [].to_set; end
        end
        class Bar
          # @return [Enumerable<Integer>]
          def block_pins
            foo = Foo.new
            foo.pins_by_class(Integer)
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'ignores unresolved method-scoped generics returned from a bare yield' do
      checker = type_checker(%(
        class Repro
          # @generic T
          # @yieldreturn [generic<T>]
          # @return [generic<T>]
          def call
            yield
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'derives a method-scoped generic return type from a block result' do
      checker = type_checker(%(
        class Repro
          # @generic T
          # @yieldreturn [generic<T>]
          # @return [generic<T>]
          def call
            yield
          end
        end
        # @type [String]
        x = Repro.new.call { 123 }
        x
      ))
      expect(checker.problems.map(&:message))
        .to eq(['Declared type String does not match inferred type Integer for variable x'])
    end

    it 'ignores generic resolution failures with only one arg' do
      checker = type_checker(%(
        # @generic T
        # @param path [String]
        # @param klass [Class<generic<T>>]
        # @return [void]
        def code_object_at path, klass = Integer
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does not complain on select { is_a? } pattern' do
      checker = type_checker(%(
        # @param arr [Enumerable<Object>}
        # @return [Enumerable<Integer>]
        def downcast_arr(arr)
          arr.select { |pin| pin.is_a?(Integer) }
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does not complain on adding nil to types via return value' do
      checker = type_checker(%(
        # @param bar [Integer]
        # @return [Integer, nil]
        def foo(bar)
          bar
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does not complain on adding nil to types via select' do
      checker = type_checker(%(
        # @return [Float, nil]}
        def bar; rand; end

        # @param arr [Enumerable<Object>}
        # @return [Integer, nil]
        def downcast_arr(arr)
          # @type [Object, nil]
          foo = arr.select { |pin| pin.is_a?(Integer) && bar }.last
          foo
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'inherits param tags from superclass methods' do
      checker = type_checker(%(
        class Foo
          # @param arg [Integer]
          # @return [void]
          def meth arg
          end
        end

        class Bar < Foo
          def meth arg
          end
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'understands Open3 methods' do
      checker = type_checker(%(
        require 'open3'

        # @return [void]
        def run_command
          # @type [Hash{String => String}]
          foo = {'foo' => 'bar'}
          Open3.capture2e(foo, 'ls', chdir: '/tmp')
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    context 'with class name available in more than one gate' do
      let(:checker) do
        type_checker(%(
          module Foo
            module Bar
              class Symbol
              end
            end
          end

          module Foo
            module Baz
              class Quux
                # @return [void]
                def foo
                  objects_by_class(Bar::Symbol)
                end

                # @generic T
                # @param klass [Class<generic<T>>]
                # @return [Set<generic<T>>]
                def objects_by_class klass
                  # @type [Set<generic<T>>]
                  s = Set.new
                  s
                end
              end
            end
          end
        ))
      end

      it 'resolves class name correctly in generic resolution' do
        expect(checker.problems.map(&:message)).to be_empty
      end
    end

    it 'resolves a generic type variable against a union @param type' do
      checker = type_checker(%(
        # @generic A
        # @param arg [generic<A>, nil]
        # @return [generic<A>]
        def must_nilable(arg)
          raise ArgumentError, 'arg must not be nil' if arg.nil?

          arg
        end

        # @param arg [String, nil]
        # @return [Integer]
        def via_nilable(arg) = must_nilable(arg).length
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'resolves a generic type variable when both the @param and @return types are the same union' do
      checker = type_checker(%(
        # @generic A
        # @param arg [generic<A>, nil]
        # @return [generic<A>, nil]
        def maybe(arg)
          arg
        end

        # @param arg [String, nil]
        # @return [String, nil]
        def via(arg) = maybe(arg)
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'resolves a generic type variable against a union @param type with more than two members' do
      checker = type_checker(%(
        # @generic A
        # @param arg [generic<A>, nil, Symbol]
        # @return [generic<A>]
        def must_not_nil_or_symbol(arg)
          raise ArgumentError, 'arg must not be nil or a Symbol' if arg.nil? || arg.is_a?(Symbol)

          arg
        end

        # @param arg [String, nil, Symbol]
        # @return [Integer]
        def via_triple(arg) = must_not_nil_or_symbol(arg).length
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'resolves a generic type variable against a union @param type through two layers of generic methods' do
      checker = type_checker(%(
        # @generic A
        # @param arg [generic<A>, nil]
        # @return [generic<A>]
        def layer1(arg)
          raise ArgumentError, 'arg must not be nil' if arg.nil?

          arg
        end

        # @generic A
        # @param arg [generic<A>, nil]
        # @return [generic<A>]
        def layer2(arg) = layer1(arg)

        # @param arg [String, nil]
        # @return [Integer]
        def via_layers(arg) = layer2(arg).length
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'resolves constants inside modules inside classes' do
      checker = type_checker(%(
        class Bar
          module Foo
            CONSTANT = 'hi'
          end
        end

        class Bar
          include Foo

          # @return [String]
          def baz
            CONSTANT
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'handles "while foo" flow sensitive typing correctly' do
      checker = type_checker(%(
        # @param a [String, nil]
        # @return [void]
        def foo a = nil
          b = a
          while b
              b.upcase
              b = nil if rand > 0.5
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'does flow sensitive typing even inside a block' do
      checker = type_checker(%(
        class Quux
          # @param foo [String, nil]
          #
          # @return [void]
          def baz(foo)
            bar = foo
            [].each do
              bar.upcase unless bar.nil?
            end
          end
        end))

      expect(checker.problems.map(&:location).map(&:range).map(&:start)).to be_empty
    end

    it 'accepts ivar assignments and references with no intermediate calls as safe' do
      checker = type_checker(%(
        class Foo
          def initialize
            # @type [Integer, nil]
            @foo = nil
          end

          # @return [void]
          def twiddle
            @foo = nil if rand if rand > 0.5
          end

          # @return [Integer]
          def bar
            @foo = 123
            out = @foo.round
            twiddle
            out
          end
      ))

      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'resolves self correctly in chained method calls' do
      checker = type_checker(%(
        class Foo
          # @param other [self]
          #
          # @return [Symbol, nil]
          def bar(other)
            # @type [Symbol, nil]
            baz(other)
          end

          # @param other [self]
          #
          # @return [undefined]
          def baz(other); end
        end
      ))

      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'knows that ivar references with intermediate calls are not safe' do
      checker = type_checker(%(
        class Foo
          def initialize
            # @type [Integer, nil]
            @foo = nil
          end

          # @return [void]
          def twiddle
            @foo = nil if rand if rand > 0.5
          end

          # @return [Integer]
          def bar
            @foo = 123
            twiddle
            @foo.round
          end
        end
      ))

      expect(checker.problems.map(&:message)).to eq(['Foo#bar return type could not be inferred',
                                                     'Unresolved call to round on Integer, nil'])
    end

    it 'performs simple flow-sensitive typing on lvars' do
      checker = type_checker(%(
        class Foo
          # @param bar [Integer, nil]
          # @return [::Boolean, ::Integer]
          def foo bar
            !bar || bar.abs
          end
        end
      ))

      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'performs simple flow-sensitive typing on ivars' do
      checker = type_checker(%(
        class Foo
          # @param bar [::Integer, nil]
          def initialize bar: nil
            @bar = bar
          end

          # @return [::Boolean, ::Integer]
          def foo
            !@bar || @bar.abs
          end
        end
      ))

      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'performs complex flow-sensitive typing on ivars' do
      checker = type_checker(%(
        class Foo
          # @param bar [::Array<Integer>, nil]
          def initialize bar: nil
            @bar = bar
          end

          def maybe_bar?
            return !@bar.empty? if defined?(@bar) && @bar
            false
          end
        end
      ))

      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'resolves an ivar type when it is assigned only in an ancestor class method' do
      checker = type_checker(%(
        class WidgetBase
          # @return [void]
          def run
            @name = 'set-in-run'
          end
        end

        class Widget < WidgetBase
          # @return [void]
          def test_no_block
            run
            puts @name.upcase
          end
        end
      ))

      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'resolves an ivar type when it is assigned and read within the same class' do
      checker = type_checker(%(
        class Widget
          # @return [void]
          def run
            @name = 'set-in-run'
          end

          # @return [void]
          def test_no_block
            run
            puts @name.upcase
          end
        end
      ))

      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'resolves an ivar type across files when it is assigned only in an ancestor class method' do
      base = Solargraph::Source.load_string(%(
        class WidgetBase
          # @return [void]
          def run
            @name = 'set-in-run'
          end
        end
      ), 'widget_base.rb')
      sub = Solargraph::Source.load_string(%(
        class Widget < WidgetBase
          # @return [void]
          def test_no_block
            run
            puts @name.upcase
          end
        end
      ), 'widget.rb')
      api_map = Solargraph::ApiMap.new
      api_map.catalog(Solargraph::Bench.new(source_maps: [
                                              Solargraph::SourceMap.map(base),
                                              Solargraph::SourceMap.map(sub)
                                            ]))
      checker = described_class.new('widget.rb', api_map: api_map, level: :strong)

      expect(checker.problems.map(&:message)).to eq([])
    end

    # base.rb sorts first, so the combined @foo pin takes its location, and
    # the subclass assignment sits past base.rb's last line
    it 'infers an ivar assigned in both an ancestor and a subclass file' do
      base = Solargraph::Source.load_string(%(
        class Base
          def initialize
            @foo = 'x'.
              freeze
          end
        end
      ), 'base.rb')
      sub = Solargraph::Source.load_string(%(
        class Sub < Base
          # @return [String]
          def foo
            @foo
          end

          # @param value [String]
          # @return [void]
          def foo= value
            @foo = value
          end
        end
      ), 'sub.rb')
      api_map = Solargraph::ApiMap.new
      api_map.catalog(Solargraph::Bench.new(source_maps: [
                                              Solargraph::SourceMap.map(base),
                                              Solargraph::SourceMap.map(sub)
                                            ]))
      checker = described_class.new('sub.rb', api_map: api_map, level: :strong)

      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'supports !@x.nil && @x.y' do
      checker = type_checker(%(
        class Bar
          # @param foo [String, nil]
          def initialize(foo)
            @foo = foo
          end

          def foo?
            !@foo.nil? && @foo.upcase == 'FOO'
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'uses cast type instead of defined type' do
      checker = type_checker(%(
        # frozen_string_literal: true

        class Base; end

        class Subclass < Base
          # @return [String]
          attr_reader :bar
        end

        class Foo
          # @param bases [::Array<Base>]
          # @return [void]
          def baz(bases)
            # @param sub [Subclass]
            bases.each do |sub|
              puts sub.bar
            end
          end
        end
      ))

      # expect 'sub' to be treated as 'Subclass' inside the block, and
      # an error when trying to declare sub as Subclass
      expect(checker.problems.map(&:message)).not_to include('Unresolved call to bar on Base')
    end

    it 'trusts a Hash lookup guarded by key?' do
      checker = type_checker(%(
        # @param h [Hash{String => Integer}]
        # @param k [String]
        # @return [Integer]
        def foo h, k
          return 0 unless h.key?(k)
          h[k] + 1
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'reports an unguarded Hash lookup' do
      checker = type_checker(%(
        # @param h [Hash{String => Integer}]
        # @param k [String]
        # @return [Integer]
        def foo h, k
          h[k] + 1
        end
      ))
      expect(checker.problems.map(&:message)).to include('Unresolved call to + on Integer, nil')
    end

    it 'trusts a Hash lookup after an ||= on it' do
      checker = type_checker(%(
        # @param h [Hash{String => Array<String>}]
        # @param k [String]
        # @return [Array<String>]
        def foo h, k
          h[k] ||= []
          h[k] << 'a'
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'reports a Hash lookup after an ||= that can assign nil' do
      checker = type_checker(%(
        # @param k [String]
        # @return [Integer, nil]
        def find k; end

        # @param h [Hash{String => Integer}]
        # @param k [String]
        # @return [Integer]
        def foo h, k
          h[k] ||= find(k)
          h[k] + 1
        end
      ))
      expect(checker.problems.map(&:message)).to include('Unresolved call to + on Integer, nil')
    end

    it 'reports a Hash lookup after an ||= of an unknown value' do
      checker = type_checker(%(
        # @param h [Hash{String => Integer}]
        # @param k [String]
        # @return [Integer]
        def foo h, k
          h[k] ||= undefined_call
          h[k] + 1
        end
      ))
      expect(checker.problems.map(&:message)).to include('Unresolved call to + on Integer, nil')
    end

    it 'resolves super inside define_method with a literal name' do
      checker = type_checker(%(
        class Foo
          # @return [Integer]
          def bar
            1
          end
        end

        class Baz < Foo
          define_method(:bar) do
            super().upcase
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Unresolved call to upcase on Integer'])
    end

    it 'does not report super inside define_method with a computed name' do
      checker = type_checker(%(
        class Foo
          # @return [Integer]
          def bar
            1
          end
        end

        class Baz < Foo
          %i[bar].each do |name|
            define_method(name) do
              super()
            end
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'reports super inside define_method when no ancestor defines the method' do
      checker = type_checker(%(
        class Foo; end

        class Baz < Foo
          define_method(:bar) do
            super()
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Unresolved call to super'])
    end

    it 'reports implicit-argument super inside define_method' do
      checker = type_checker(%(
        class Foo
          # @return [Integer]
          def bar
            1
          end
        end

        class Baz < Foo
          define_method(:bar) do
            super
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Unresolved call to super'])
    end

    it 'reports super inside a block outside any method' do
      checker = type_checker(%(
        class Foo
          # @return [Integer]
          def bar
            1
          end
        end

        class Baz < Foo
          tap do
            super()
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Unresolved call to super'])
    end

    it 'resolves super inside define_method in a singleton class as a class method' do
      checker = type_checker(%(
        class Foo
          # @return [String]
          def self.bar
            'bar'
          end

          # @return [Integer]
          def bar
            1
          end
        end

        class Baz < Foo
          class << self
            define_method(:bar) do
              super().foo
            end
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Unresolved call to foo on String'])
    end

    it 'does not validate a non-delegating override against its ancestor return tag' do
      checker = type_checker(%(
        class Base
          # @return [Boolean]
          # @return [void]
          def process
            true
          end
        end

        class Sub < Base
          def process
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'types a method ending in an index assignment as the assigned value' do
      checker = type_checker(%(
        class Foo
          def initialize
            # @type [Hash{Integer => String, Symbol}]
            @cache = {}
          end

          # @return [String]
          def bar
            @cache[1] = :in_process
            @cache[1] = baz
          end

          # @return [String]
          def baz
            'baz'
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'still checks the value passed to an index assignment' do
      checker = type_checker(%(
        class Foo
          def initialize
            # @type [Hash{Integer => String}]
            @cache = {}
          end

          # @return [Integer]
          def bar
            @cache[1] = 123
          end
        end
      ))
      # The parameter name comes from core RBS and varies by rbs version
      expect(checker.problems.map(&:message))
        .to contain_exactly(/\AWrong argument type for Hash#\[\]=: \w+ expected String, received Integer\z/)
    end

    it 'still reports an assignment to an undefined attribute' do
      checker = type_checker(%(
        class Foo; end

        # @return [String]
        def bar
          Foo.new.baz = 'baz'
        end
      ))
      expect(checker.problems.map(&:message)).to include('Unresolved call to baz= on Foo')
    end

    it 'reports an unresolved call in an assigned value, not the assignment' do
      checker = type_checker(%(
        class Foo
          # @return [String]
          attr_accessor :baz
        end

        # @param foo [Foo]
        # @param value [String, nil]
        # @return [void]
        def bar foo, value
          foo.baz = value.upcase
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Unresolved call to upcase on String, nil'])
    end

    it 'does not report a resolved setter whose assigned value cannot be inferred' do
      checker = type_checker(%(
        class Foo
          # @return [Integer]
          attr_accessor :baz
        end

        # @param foo [Foo]
        # @param options [Hash{String => undefined}]
        # @return [void]
        def bar foo, options
          foo.baz = options['baz']
        end
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it "picks Hash#fetch's Hash::_Key-typed overload for a Symbol key instead of merging in the block form's generic" do
      checker = type_checker(%(
        class Foo; end

        class Holder
          # @return [Hash{Symbol => Class<Foo>}]
          def registry
            { x: Foo }
          end

          # @return [Foo]
          def use_it
            # @type [Class<Foo>]
            clazz = registry.fetch(:x)
            clazz.new
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'resolves super to the nearest override, not every ancestor' do
      checker = type_checker(%(
        class GrandParent
          # @return [String]
          def foo
            'hello'
          end
        end

        class Parent < GrandParent
          # @return [Integer]
          def foo
            42
          end
        end

        class Child < Parent
          # @return [Integer]
          def foo
            super
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'resolves the result generic of a blockless Enumerator so with_index reports the mapped array' do
      checker = type_checker(%(
        class Foo
          # @param items [::Array<String>]
          # @return [::Array<Integer>]
          def bar(items)
            items.map.with_index { |_, idx| idx }
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'reports the receiver itself when with_index runs over an each Enumerator' do
      checker = type_checker(%(
        class Foo
          # @param items [::Array<String>]
          # @return [::Array<String>]
          def bar(items)
            items.each.with_index { |_, idx| idx }
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'types the yielded pair of each_with_index.map' do
      checker = type_checker(%(
        # @param s [Symbol]
        # @return [void]
        def take_sym s; end

        # @return [Array<String>]
        def names
          []
        end

        names.each_with_index.map do |pair|
          take_sym pair
        end
      ))
      expect(checker.problems.map(&:message)).to eq(
        ['Wrong argument type for #take_sym: s expected Symbol, received Array(String, Integer)']
      )
    end

    it 'types block parameters and the result of map.with_index' do
      checker = type_checker(%(
        # @param s [Symbol]
        # @return [void]
        def take_sym s; end

        # @param items [Array<Integer>]
        # @return [Array<Integer>]
        def doubled items
          items.map.with_index { |item, idx| take_sym idx; item * 2 }
        end
      ))
      expect(checker.problems.map(&:message)).to eq(
        ['Wrong argument type for #take_sym: s expected Symbol, received Integer']
      )
    end

    it 'infers the return type of a call with a numbered block parameter' do
      checker = type_checker(%(
        # @param xs [Array<String>]
        # @param x [String]
        # @return [Boolean]
        def numbered(xs, x)
          xs.any? { x.include?(_1) }
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'infers the return type of a call with an explicit block parameter' do
      checker = type_checker(%(
        # @param xs [Array<String>]
        # @param x [String]
        # @return [Boolean]
        def explicit(xs, x)
          xs.any? { |s| x.include?(s) }
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'treats a numbered block as a block instead of a blockless call' do
      checker = type_checker(%(
        # @param xs [Array<String>]
        # @return [Array<String>]
        def numbered_map(xs)
          xs.map { _1.upcase }
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'infers the type of a numbered block parameter' do
      checker = type_checker(%(
        # @param xs [Array<String>]
        # @return [Array<String>]
        def numbered_map(xs)
          xs.map { _1.no_such_method }
        end
      ))
      expect(checker.problems.map(&:message)).to include('Unresolved call to no_such_method on String')
    end

    it 'infers the type of an implicit `it` block parameter' do
      checker = type_checker(%(
        # @param xs [Array<String>]
        # @return [Array<String>]
        def it_map(xs)
          xs.map { it.upcase }
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'catches a return tag that disagrees with an `it` block' do
      checker = type_checker(%(
        # @param xs [Array<String>]
        # @return [Array<Integer>]
        def it_mismatch(xs)
          xs.map { it }
        end
      ))
      expect(checker.problems.map(&:message))
        .to include('Declared return type ::Array<::Integer> does not match inferred type ::Array<::String> for #it_mismatch')
    end

    it 'catches a return tag that disagrees with an explicit block parameter' do
      checker = type_checker(%(
        # @param xs [Array<String>]
        # @return [Array<Integer>]
        def ex_mismatch(xs)
          xs.map { |s| s }
        end
      ))
      expect(checker.problems.map(&:message))
        .to include('Declared return type ::Array<::Integer> does not match inferred type ::Array<::String> for #ex_mismatch')
    end

    it 'accepts `it` used as an argument' do
      checker = type_checker(%(
        # @param xs [Array<String>]
        # @param x [String]
        # @return [Boolean]
        def with_it(xs, x)
          xs.any? { x.include?(it) }
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'lets a local variable named `it` take precedence over the implicit parameter' do
      checker = type_checker(%(
        # @return [Array<Integer>]
        def shadowed
          it = 5
          ['a'].map { it }
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'gives a nested block its own parameter alongside an outer `it`' do
      checker = type_checker(%(
        # @param xs [Array<Array<String>>]
        # @return [Array<Array<String>>]
        def nested(xs)
          xs.map { it.map { |s| s.upcase } }
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'does not invent a parameter for a block that takes none' do
      checker = type_checker(%(
        # @return [Array<Integer>]
        def plain
          [1].map { 5 }
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'infers String from a backtick command' do
      checker = type_checker(%(
        class Foo
          # @return [String]
          def bar
            `echo hi`.strip
          end
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'infers String from an interpolated backtick command' do
      checker = type_checker(%q(
        class Foo
          # @return [String]
          def bar
            cmd = 'echo hi'
            `#{cmd}`.strip
          end
        end
      ))
      expect(checker.problems).to be_empty
    end

    it 'resolves the operators TrueClass and FalseClass share on Boolean' do
      checker = type_checker(%(
        class Foo
          # @return [Boolean]
          def flag; true; end

          # @return [Boolean]
          def combined
            flag & flag
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'accepts anonymous splat forwarding to super' do
      checker = type_checker(%(
        class Foo
          # @param arg [String]
          # @param kwarg [String]
          def initialize(arg, kwarg:); end
        end

        class FooProxy < Foo
          def initialize(*, **)
            super
          end
        end

        FooProxy.new('my arg', kwarg: 'my kwarg')
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'accepts ... forwarding' do
      checker = type_checker(%(
        class Foo
          # @param arg [String]
          # @param kwarg [String]
          def initialize(arg, kwarg:); end
        end

        class FooProxy < Foo
          def initialize(...)
            super(...)
          end
        end

        FooProxy.new('my arg', kwarg: 'my kwarg')
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'resolves calls on class variables in a namespace body' do
      checker = type_checker(%(
        module Foo
          @@bar = 'bar'
          @@bar.upcase
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'accepts ... forwarding from a class method to new' do
      checker = type_checker(%(
        class Base
          # @return [Array<String>]
          def self.load(...)
            new(...).load
          end

          # @return [Array<String>]
          def load
            []
          end
        end

        class Sub < Base
          # @param name [String]
          def initialize(name)
            super()
            @name = name
          end
        end

        Sub.load('foo')
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'reports an incompatible assignment to a global declared in core RBS and keeps the declared type' do
      checker = type_checker(%(
        # @return [void]
        def swap
          $stderr = 42
        end

        # @return [void]
        def log
          $stderr.puts 'x'
        end
      ))
      expect(checker.problems.map(&:message))
        .to eq(['Declared type IO does not match inferred type Integer for variable $stderr'])
      expect(checker.problems.first.location.range.start.line).to eq(3)
    end

    it 'ignores an untyped assignment to a global declared in core RBS and keeps the declared type' do
      checker = type_checker(%(
        # @return [void]
        def swap
          $stderr = unknown_thing
        end

        # @return [void]
        def log
          $stderr.puts 'x'
        end
      ))
      expect(checker.problems.map(&:message)).to eq(['Unresolved call to unknown_thing'])
    end

    it 'keeps inferring undeclared globals from their assignments' do
      checker = type_checker(%(
        # @return [void]
        def swap
          $my_global = 'x'
        end

        # @return [void]
        def log
          $my_global.upcase
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'accepts anonymous *, ** and & forwarding to a call' do
      checker = type_checker(%(
        class Foo
          # @param arg [String]
          # @param kwarg [String]
          # @return [void]
          def bar(arg, kwarg:); end

          # @return [void]
          def baz(*, **, &)
            bar(*, **, &)
          end
        end

        Foo.new.baz('my arg', kwarg: 'my kwarg')
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    it 'resolves a repeated core-method call on a var reassigned mid-method after a reopened-class call' do
      checker = type_checker(%(
        class String
          # @return [String]
          def depunctuate
            self
          end
        end

        # @param str [String]
        # @param other [String]
        # @return [String]
        def go(str, other)
          str = str.gsub(other.depunctuate, other)
          str = str.gsub(other, other)
          str.gsub(other, other)
        end
      ))
      expect(checker.problems.map(&:message)).to eq([])
    end

    # TypeChecker.load_string builds a bare ApiMap, so a gem's own pins -
    # Forwardable's def_delegators among them - are not available. Cataloging a
    # Bench with external_requires loads just the gems named in `requires`.
    #
    # @param code [String]
    # @param requires [::Array<String>]
    # @return [Solargraph::TypeChecker]
    def type_checker_with_gems code, requires
      rules = Solargraph::TypeChecker::Rules.new(:strong, {})
      api_map = Solargraph::ApiMap.new(loose_unions: !rules.require_all_unique_types_support_call?)
      source = Solargraph::Source.load_string(code, 'test.rb')
      bench = Solargraph::Bench.new(source_maps: [Solargraph::SourceMap.map(source)],
                                    external_requires: requires)
      api_map.catalog bench
      Solargraph::TypeChecker.new('test.rb', api_map: api_map, level: :strong, rules: rules)
    end

    it 'resolves methods delegated from an instance variable' do
      checker = type_checker_with_gems(%(
        require 'forwardable'

        class Records
          # @return [Integer]
          def size; 3; end
        end

        class Holder
          extend Forwardable

          def_delegators :@records, :size

          # @return [void]
          def initialize
            # @type [Records]
            @records = Records.new
          end

          # @return [Integer]
          def total
            size
          end
        end
      ), ['forwardable'])
      expect(checker.problems).to be_empty
    end

    it 'resolves methods delegated from a class variable' do
      checker = type_checker_with_gems(%(
        require 'forwardable'

        class Records
          # @return [Integer]
          def size; 3; end
        end

        class Holder
          extend Forwardable

          def_delegators :@@records, :size

          # @type [Records]
          @@records = Records.new

          # @return [Integer]
          def total
            size
          end
        end
      ), ['forwardable'])
      expect(checker.problems).to be_empty
    end

    it 'resolves methods delegated through another method' do
      checker = type_checker_with_gems(%(
        require 'forwardable'

        class Records
          # @return [String]
          def label; 'x'; end
        end

        class Holder
          extend Forwardable

          def_delegators :records, :label

          # @return [Records]
          def records
            Records.new
          end

          # @return [String]
          def name
            label
          end
        end
      ), ['forwardable'])
      expect(checker.problems).to be_empty
    end

    it 'takes the @!method tag for a delegation whose receiver does not resolve' do
      checker = type_checker_with_gems(%(
        require 'forwardable'

        class Context
        end

        class Holder
          extend Forwardable

          # @return [Context]
          def context
            Context.new
          end

          # @!method label
          #   @return [String]
          def_delegators :context, :label
        end
      ), ['forwardable'])
      expect(checker.problems).to be_empty
    end

    it 'reports the receiver, not the delegation, when neither declares a type' do
      checker = type_checker_with_gems(%(
        require 'forwardable'

        class Records
          # @return [String]
          def label; 'x'; end
        end

        class Holder
          extend Forwardable

          def records
            @records
          end

          def_delegators :records, :label
        end
      ), ['forwardable'])
      expect(checker.problems.map(&:message)).to contain_exactly('Missing @return tag for Holder#records')
    end

    it 'resolves a delegated method given an alias' do
      checker = type_checker_with_gems(%(
        require 'forwardable'

        class Records
          # @return [Integer]
          def size; 3; end
        end

        class Holder
          extend Forwardable

          def_delegator :@records, :size, :count

          # @return [void]
          def initialize
            # @type [Records]
            @records = Records.new
          end

          # @return [Integer]
          def total
            count
          end
        end
      ), ['forwardable'])
      expect(checker.problems).to be_empty
    end

    it 'passes arguments and blocks through a delegated method' do
      checker = type_checker_with_gems(%(
        require 'forwardable'

        class Records
          # @param n [Integer]
          # @return [String]
          def at(n); 'x'; end

          # @yieldparam item [String]
          # @return [Array<String>]
          def each_item(&blk); ['a'].each(&blk); end
        end

        class Holder
          extend Forwardable

          def_delegators :@records, :at, :each_item

          # @return [void]
          def initialize
            # @type [Records]
            @records = Records.new
          end

          # @return [String]
          def first_at
            at(0)
          end

          # @return [Array<String>]
          def items
            each_item { |item| item.upcase }
          end
        end
      ), ['forwardable'])
      expect(checker.problems).to be_empty
    end

    it 'does not delegate without extending Forwardable' do
      checker = type_checker_with_gems(%(
        require 'forwardable'

        class Records
          # @return [Integer]
          def size; 3; end
        end

        class Holder
          def_delegators :@records, :size

          # @return [void]
          def initialize
            # @type [Records]
            @records = Records.new
          end

          # @return [Integer]
          def total
            size
          end
        end
      ), ['forwardable'])
      expect(checker.problems.map(&:message)).to include('Unresolved call to size')
    end

    it 'does not report the statement that declares a delegation or an alias' do
      checker = type_checker_with_gems(%(
        require 'forwardable'

        class Widget
          extend Forwardable

          # @return [String]
          def name; 'x'; end

          alias_method :title, :name

          def_delegators :@parts, :size

          # @return [void]
          def initialize
            # @type [Array<String>]
            @parts = []
          end

          # @return [String]
          def label
            title
          end

          # @return [Integer]
          def count
            size
          end
        end
      ), ['forwardable'])
      expect(checker.problems).to be_empty
    end

    it 'resolves calls on variables typed by inline rbs assertions' do
      checker = type_checker(%(
        class Foo
          # @return [String, nil]
          def bar
            names = [] #: Array[String]
            names.first&.upcase
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'accepts tuple and hash variables typed by inline rbs assertions' do
      checker = type_checker(%(
        class Foo
          # @return [String, Integer, nil]
          def first
            pair = ['a', 1] #: [String, Integer]
            pair.first
          end

          # @return [Integer, nil]
          def count
            opts = { 'a' => 1 } #: Hash[String, Integer]
            opts['a']
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'accepts a subclass for an rbs singleton keyword parameter' do
      checker = type_checker(%(
        class Resource; end
        class Task < Resource; end
        class Collection
          #: (type: singleton(Resource)) -> void
          def initialize(type:); end
        end
        Collection.new(type: Task)
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'complains on an instance passed to an rbs singleton parameter' do
      checker = type_checker(%(
        class Resource; end
        class Collection
          #: (type: singleton(Resource)) -> void
          def initialize(type:); end
        end
        Collection.new(type: Resource.new)
      ))
      expect(checker.problems.map(&:message))
        .to eq ['Wrong argument type for Collection.new: type expected Class<Resource>, received Resource']
    end

    it 'complains on an inline rbs assertion that does not match' do
      checker = type_checker(%(
        x = 'x'.size #: String
      ))
      expect(checker.problems.map(&:message))
        .to eq ['Declared type String does not match inferred type Integer for variable x']
    end

    it 'complains on an inline rbs assertion that removes nil' do
      checker = type_checker(%(
        x = ENV['A'] #: String
      ))
      expect(checker.problems.map(&:message))
        .to eq ['Declared type String does not match inferred type String, nil for variable x']
    end

    it 'types method parameters from inline rbs signatures' do
      checker = type_checker(%(
        class Foo
          #: (String) -> Integer
          def bar(baz)
            baz.size
          end
        end
      ))
      expect(checker.problems.map(&:message)).to be_empty
    end

    it 'resolves Object methods on a block parameter of unknown type' do
      checker = type_checker(%(
        # @param list [Array]
        # @param name [String]
        # @return [Boolean]
        def named? list, name
          list.any? { |item| item.to_s == name }
        end
      ))
      expect(checker.problems.map(&:message)).to eq []
    end

    it 'narrows a block parameter of unknown type with is_a?' do
      checker = type_checker(%(
        # @param list [Array]
        # @return [void]
        def shout list
          list.each do |item|
            next unless item.is_a?(String)
            item.upcase
          end
        end
      ))
      expect(checker.problems.map(&:message)).to eq []
    end

    it 'still flags a type-specific call on a block parameter of unknown type' do
      checker = type_checker(%(
        # @param list [Array]
        # @return [void]
        def shout list
          list.each { |item| item.upcase }
        end
      ))
      expect(checker.problems.map(&:message)).to eq ['Unresolved call to upcase']
    end

    it 'does not resolve private Kernel methods on a value of unknown type' do
      checker = type_checker(%(
        # @param list [Array]
        # @return [void]
        def shout list
          list.each { |item| item.puts 'x' }
        end
      ))
      expect(checker.problems.map(&:message)).to eq ['Unresolved call to puts']
    end
  end
end
