# frozen_string_literal: true

module Solargraph
  module Typedef
    class Concrete < Type
      attr_reader :base, :params

      # @param base [Path, Token]
      # @param params [Array<Typeset>]
      def initialize base, *params
        super()
        @base = Typedef.tokenize(base)
        @params = params.map { |par| Typedef.tokenize(par) }
                        .map { |type| Typeset.normalize(type) }
      end

      # A token in base position that expands to a whole type takes its
      # place, so base stays a Path or Token: a Concrete gains these params,
      # and a union, which takes none, is the result.
      #
      # @return [Concrete, Typeset]
      def expand named_values
        new_base = base.expand(named_values)
        new_params = params.map { |par| par.expand(named_values) }
        return Concrete.new(new_base.base, *new_base.params, *new_params) if new_base.is_a?(Concrete)
        return new_base if new_base.is_a?(Typeset)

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
        base.nil_type?
      end

      # Whether this is void, the type of a value meant to be ignored.
      #
      # @return [Boolean]
      def void?
        base.void?
      end

      # Whether this is a duck type such as #to_s, which names a method
      # rather than a class.
      #
      # @return [Boolean]
      def duck_type?
        base.duck_type?
      end

      # Whether this is a tuple, which ComplexType#to_typedef_typeset makes
      # of a fixed-parameter Array(...) too.
      #
      # @return [Boolean]
      def tuple?
        base.tuple?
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

      # The methods, of any visibility, that a value of this type has, by
      # name, each with the definition a call runs.
      #
      # @api private
      # @param api_map [ApiMap]
      # @return [Hash{String => Pin::Method}] names in the order Ruby looks
      #   them up; empty for undefined or void
      def reachable_methods api_map
        return {} if undefined? || void?

        receiver = class_object_of || self
        api_map.get_methods(receiver.base.namespace,
                            scope: receiver.equal?(self) ? :instance : :class,
                            visibility: %i[public protected private])
               .uniq(&:name).to_h { |pin| [pin.name, pin] }
      end

      # @param api_map [ApiMap]
      # @param self_type [ComplexType, ComplexType::UniqueType]
      # @param self_receiver [Boolean]
      # @return [Hash{String => Set<Pin::Method>}]
      def callable_methods api_map, self_type, self_receiver:
        reachable_methods(api_map).select { |_name, pin| api_map.callable_from?(pin, self_type, self_receiver: self_receiver) }
                                  .transform_values { |pin| Set[pin] }
      end

      # Foo's for Class[Foo] and for Foo alike; NilClass's for nil,
      # Object's for a duck type and Array's for a tuple.
      #
      # @param api_map [ApiMap]
      # @return [Set<Pin::Base>]
      def definition_pins api_map
        api_map.get_path_pins((class_object_of || self).base.namespace).to_set
      end

      # The constants under this type's namespace: Foo's for Class[Foo]
      # and for Foo alike.
      #
      # @param api_map [ApiMap]
      # @param context [String]
      # @param gates [Array<String>]
      # @return [Array<Pin::Constant, Pin::Namespace>]
      def reachable_constants api_map, context, *gates
        return [] if undefined? || void?

        receiver = class_object_of || self
        api_map.get_constants(receiver.base.namespace, context, *gates)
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
