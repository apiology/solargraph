# frozen_string_literal: true

module Solargraph
  module Typedef
    class Concrete < Type
      attr_reader :base, :params

      # @param base [Path, Token]
      # @param params [Array<Path, Token, Typeset>]
      # @param angled [Boolean] ComplexType spelled this Hash Hash<K, V>
      #   rather than Hash{K => V}; both mean the same
      def initialize base, *params, angled: false
        super()
        @base = Typedef.tokenize(base)
        @params = params.map { |par| Typedef.tokenize(par) }
        @angled = angled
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

      # @yieldreturn [Type]
      def combine_via other
        yield self, other
      end

      def order_nil_last
        self
      end

      # @param enclosing [String]
      # @return [Concrete]
      def self_for enclosing
        to_s_for_complex_type == enclosing ? SELF : self
      end

      # (see ComplexType::UniqueType#reachable_method_stack)
      #
      # @param api_map [ApiMap]
      # @param method_name [String]
      # @return [Array<Pin::Method>]
      def reachable_method_stack api_map, method_name
        # explicit: false skips arity checking; the duck type
        # only tells us the method exists, not its signature
        return [Pin::DuckMethod.new(name: method_name, source: :chain, explicit: false)] if duck_method?(method_name)

        api_map.get_method_stack(namespace_tag, method_name, scope: lookup_scope)
      end

      # Yields this type and its definition of +method_name+, and returns what
      # the block gives; undefined, without yielding, when this type does
      # not resolve +method_name+. A type naming a constant of several
      # classes yields each of them instead (see Type#call_return_type).
      #
      # @param method_name [String]
      # @param api_map [ApiMap]
      # @yieldparam candidate_receiver [Concrete]
      # @yieldparam method_pin [Pin::Method]
      # @yieldreturn [Type]
      # @return [Type]
      def call_return_type method_name, api_map, &return_type_on
        # a constant naming several classes calls the method on each
        named = api_map.constant_type(namespace_tag, scope: lookup_scope)
        return named.to_typedef_typeset.call_return_type(method_name, api_map, &return_type_on) if named

        # A call dispatches only to the first definition in lookup order
        pin = Pin::Method.with_rbs_overloads(reachable_method_stack(api_map, method_name))
        return Typeset::UNDEFINED if pin.nil?

        yield self, pin
      end

      def to_s
        "#{base}#{params_to_s}"
      end

      def to_complex_type
        # ComplexType's tag for the root namespace is Class<>
        return ComplexType::ROOT if base.is_a?(Path) && base.root?

        ComplexType.try_parse(to_s_for_complex_type)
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

      # The tag of the class whose methods a value of this type answers,
      # with its type parameters so ApiMap can resolve their generics:
      # 'Array<String>' for Array[String], 'Foo' for Class[Foo].
      #
      # @return [String]
      def namespace_tag
        return 'Object' if duck_type?

        # ApiMap#get_method_stack finds no namespace by a rooted name
        (class_object_of || self).to_s_for_complex_type.delete_prefix('::')
      end

      # @return [Symbol]
      def lookup_scope
        class_object_of ? :class : :instance
      end

      def duck_type?
        base.to_s.start_with?('#')
      end

      # @param method_name [String]
      def duck_method? method_name
        duck_type? && base.to_s[1..] == method_name
      end

      # @return [String]
      def params_to_s
        return '' if params.empty?
        "#{brackets.first}#{params.join(', ')}#{brackets.last}"
      end

      # The params in ComplexType syntax: Hash{K => V} for a Hash unless
      # it was spelled Hash<K, V>, and Array(A, B) for a Tuple, which
      # ComplexType spells as an Array.
      #
      # @return [String]
      def params_to_s_for_complex_type
        return '' if @params.empty?

        tags = params.map(&:to_s_for_complex_type)
        return "{#{tags.first} => #{tags.last}}" if base.to_s == 'Hash' && !@angled
        return "(#{tags.join(', ')})" if base.to_s == 'Tuple'

        "<#{tags.join(', ')}>"
      end
    end
  end
end
