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
        return {} unless any_generic? && type.is_a?(Concrete)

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

      # @return [Boolean] true if base or any param contains a generic
      #   placeholder anywhere in its own structure
      def any_generic?
        all.any?(&:any_generic?)
      end

      # A Concrete is a single member from the any/all-of-immediate-members
      # question (see Type), so the two coincide for it.
      # @return [Boolean]
      def all_generic?
        any_generic?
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

      # A lone type has one member, so there is one pair to make.
      #
      # @param other [Type]
      # @yieldparam mine [self]
      # @yieldparam theirs [Type]
      # @yieldreturn [Type]
      # @return [Type]
      def combine_via other
        yield self, other
      end

      # A lone type has no members to reorder.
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

      # Yields the name of this type's base when it names a constant,
      # and renames the base to what the block returns, rooted.
      #
      # @yieldparam name [String]
      # @yieldreturn [String, nil]
      # @return [Concrete, nil]
      def qualify_parts
        return nil if undefined?
        return self if names_no_constant?

        fqns = yield base.to_s_for_complex_type
        Concrete.new(Path.new(fqns, rooted: true), *params) if fqns
      end

      # Every definition of +method_name+ on this type, of any visibility,
      # highest precedence first; empty when the method does not resolve.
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
        # A call dispatches to the highest-precedence definition only
        pin = Pin::Method.with_overloaded_signatures(reachable_method_stack(api_map, method_name))
        return Typeset::UNDEFINED if pin.nil?

        yield self, pin
      end

      # Every method reachable on a value of this type, of any visibility:
      # the class methods of Foo for Class[Foo], otherwise the instance
      # methods of this type.
      #
      # @param api_map [ApiMap]
      # @return [Array<Pin::Method>]
      def reachable_methods api_map
        return [] if undefined? || to_s == 'void'

        receiver = class_object_of || self
        api_map.get_methods(receiver.base.to_s,
                            scope: receiver.equal?(self) ? :instance : :class,
                            visibility: %i[public protected private])
      end

      # Foo's for Class[Foo] and for Foo alike; NilClass's for nil,
      # Object's for a duck type and Array's for a tuple.
      #
      # @param api_map [ApiMap]
      # @return [Array<Pin::Base>]
      def definition_pins api_map
        name = (class_object_of || self).base.to_s
        name = 'NilClass' if name.casecmp('nil').zero?
        name = 'Object' if name.start_with?('#')
        name = 'Array' if name == 'Tuple'
        api_map.get_path_pins(name)
      end

      # The constants under this type's namespace: Foo's for Class[Foo]
      # and for Foo alike.
      #
      # @param api_map [ApiMap]
      # @param context [String]
      # @param gates [Array<String>]
      # @return [Array<Pin::Constant, Pin::Namespace>]
      def reachable_constants api_map, context, *gates
        return [] if undefined? || to_s == 'void'

        receiver = class_object_of || self
        api_map.get_constants(receiver.base.to_s, context, *gates)
      end

      def to_s
        "#{base}#{params_to_s}"
      end

      # @return [self]
      def to_typedef_typeset
        self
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

      # Whether this type's base is known not to be a constant to look
      # up: self, nil, a literal, void, a generic, Tuple, the root, an
      # RBS interface, or Boolean.
      #
      # @return [Boolean]
      def names_no_constant?
        name = base.to_s
        if base.is_a?(Token)
          %w[self nil true false void Tuple].include?(name) || base.generic? || name.match?(/\A(:|"|'|-?\d)/)
        else
          name.empty? || name.start_with?('_') || name.include?('::_') || name == 'Boolean'
        end
      end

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
