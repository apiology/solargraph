# frozen_string_literal: true

module Solargraph
  module Typedef
    class Concrete < Type
      attr_reader :base, :params

      # @param base [Path, Token]
      # @param params [Array<Path, Token, Typeset>]
      def initialize base, *params
        super()
        @base = Typedef.tokenize(base)
        @params = params.map { |par| Typedef.tokenize(par) }
      end

      # @return [Concrete]
      def expand named_values
        new_base = base.expand(named_values)
        new_params = params.map { |par| par.expand(named_values) }
        Concrete.new(new_base, *new_params)
      end

      # @param type [Type, nil]
      # @return [Hash]
      def extract_generics type
        return {} unless generic? && type.is_a?(Concrete)

        extracted = base.extract_generics(type.base) || {}
        params.map.with_index { |par, idx| extracted.merge!(par.extract_generics(type.params[idx])) }
        extracted
      end

      # @param api_map [ApiMap]
      # @param gates [Array<String>]
      # @return [Concrete]
      def resolve_rooted api_map, gates
        new_base = base.resolve_rooted(api_map, gates)
        new_params = params.map { |par| par.resolve_rooted(api_map, gates) }
        Concrete.new(new_base, *new_params)
      end

      def resolved?
        base.resolved? && params.all?(&:resolved?)
      end

      # @return [Symbol]
      def scope
        %w[Class Module].include?(base.to_s) ? :class : :instance
      end

      def class?
        scope == :class
      end

      def instance?
        scope == :instance
      end

      def expanded?
        base.expanded? && params.all?(&:expanded?)
      end

      def generic?
        all.any?(&:generic?)
      end

      def nullable?
        base.to_s == 'nil'
      end

      def rooted?
        all.all?(&:rooted?)
      end

      def undefined?
        to_s == 'undefined'
      end

      def defined?
        !undefined?
      end

      def flat_types
        [self]
      end

      # Merges this type with +other+, the block giving the merged type
      # (see Type#combine_via). A Concrete is a single type, so the block
      # runs once, on this type and +other+ whole.
      #
      # @param other [Type]
      # @yieldparam mine [self]
      # @yieldparam theirs [Type]
      # @yieldreturn [Type]
      # @return [Type]
      def combine_via other
        yield self, other
      end

      # This type with nil moved to the end (see Type#order_nil_last). A
      # Concrete is a single type, so there is nothing to move.
      #
      # @return [self]
      def order_nil_last
        self
      end

      # @param enclosing [String]
      # @return [Concrete]
      def self_for enclosing
        to_s_for_complex_type == enclosing ? SELF : self
      end

      # Every definition of +method_name+ on this type, of any visibility,
      # in method lookup order (prepended modules, the class, included
      # modules, then superclasses); empty when the method does not resolve.
      #
      # @param api_map [ApiMap]
      # @param method_name [String]
      # @return [Array<Pin::Method>]
      def reachable_method_stack api_map, method_name
        receiver = class_object_of || self
        api_map.get_method_stack(receiver.base.to_s, method_name,
                                 scope: receiver.equal?(self) ? :instance : :class)
      end

      # Yields this type and its definition of +method_name+, and returns what
      # the block gives; undefined, without yielding, when this type does
      # not resolve +method_name+.
      #
      # @param method_name [String]
      # @param api_map [ApiMap]
      # @yieldparam candidate_receiver [Concrete]
      # @yieldparam method_pin [Pin::Method]
      # @yieldreturn [Type]
      # @return [Type]
      def call_return_type method_name, api_map
        # A call dispatches only to the first definition in lookup order
        pin = Pin::Method.with_overloaded_signatures(reachable_method_stack(api_map, method_name))
        return Typeset::UNDEFINED if pin.nil?

        yield self, pin
      end

      def to_s
        "#{base}#{params_to_s}"
      end

      def to_complex_type
        if params.empty?
          ComplexType.try_parse(base.to_s_for_complex_type)
        elsif base.to_s == 'Hash'
          ComplexType.try_parse("#{base.to_s_for_complex_type}{#{params.first.to_s_for_complex_type} => #{params.last.to_s_for_complex_type}}")
        else
          ComplexType.try_parse("#{base.to_s_for_complex_type}<#{params.map(&:to_s_for_complex_type).join(', ')}>")
        end
      end

      def to_s_for_complex_type
        "#{base.to_s_for_complex_type}#{params_to_s_for_complex_type}"
      end

      # @return [Array<Path, Token, Type>]
      def all
        [base] + params
      end

      # @return [Array<String>]
      def brackets
        ['[', ']']
      end

      ROOT = Concrete.new(Path::ROOT)
      SELF = Concrete.new(Token.new('self'))
      UNDEFINED = Concrete.new(Typedef.tokenize('undefined'))

      private

      # The type this one is the class object of: Foo for Class[Foo] or
      # Module[Foo]. A bare Class, or one over several types, names no one
      # type.
      #
      # @return [Concrete, nil]
      def class_object_of
        return nil unless class? && params.length == 1

        param = params.first
        return Concrete.new(param) if param.is_a?(Path)
        return nil unless param.is_a?(Type)

        members = param.flat_types
        members.first if members.length == 1
      end

      # @return [String]
      def params_to_s
        return '' if params.empty?
        "#{brackets.first}#{params.join(', ')}#{brackets.last}"
      end

      # @return [String]
      def params_to_s_for_complex_type
        return '' if @params.empty?
        "<#{params.map(&:to_s_for_complex_type).join(', ')}>"
      end
    end
  end
end
