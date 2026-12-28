# frozen_string_literal: true

module Solargraph
  module Typedef
    class Typeset < Type
      # @return [Array<Type>]
      attr_reader :types

      # @param types [Array<Typeset, Concrete>]
      def initialize types
        super()
        # @todo Slightly naive reduction of nested typesets to types
        @types = types.flat_map do |type_or_set|
          if type_or_set.is_a?(Typeset)
            type_or_set.types
          elsif type_or_set.is_a?(Concrete) && type_or_set.base.is_a?(Typeset) && type_or_set.params.empty?
            type_or_set.base.types
          else
            type_or_set
          end
        end
        reduce!
      end

      # @param named_values [Hash]
      def expand named_values
        Typeset.new(types.map { |type| type.expand(named_values) })
      end

      # @param typeset [Typeset, nil]
      def extract_generics typeset
        return {} unless any_generic? && typeset.is_a?(Typeset)
        extracted = {}
        types.each.with_index { |type, idx| extracted.merge! type.extract_generics(typeset.types[idx]) }
        extracted
      end

      def resolve_rooted api_map, gates
        Typeset.new(types.map { |type| type.resolve_rooted(api_map, gates) })
      end

      # @return [Boolean] true if any member contains a generic
      #   placeholder anywhere in its own structure
      def any_generic?
        types.any?(&:any_generic?)
      end

      # @return [Boolean] true if every member contains a generic
      #   placeholder anywhere in its own structure
      def all_generic?
        types.all?(&:any_generic?)
      end

      def rooted?
        types.all?(&:rooted?)
      end

      def resolved?
        types.all?(&:resolved?)
      end

      def expanded?
        types.all?(&:expanded?)
      end

      # @return [ComplexType]
      def to_complex_type
        ComplexType.new(types.map(&:to_complex_type))
      end

      def flat_types
        types.flat_map(&:flat_types)
      end

      def nullable?
        types.any?(&:nullable?)
      end

      # Rebuilds this typeset from each member's #qualify_parts. A member
      # that does not resolve makes the whole type unresolvable, since a
      # typeset with a missing member is not one.
      #
      # @yieldparam name [String]
      # @yieldreturn [String, nil]
      # @return [Typeset, nil]
      def qualify_parts &block
        parts = types.map { |type| type.qualify_parts(&block) }
        Typeset.new(parts) unless parts.any?(&:nil?)
      end

      # True if this typeset contains both of the literal types, +true+ and
      # +false+. RBS defines +bool+ as +true | false+, which Solargraph
      # represents as +Boolean+.
      #
      # @return [Boolean]
      def boolean_literals?
        literals = types.select { |type| boolean_literal?(type) }.map(&:to_s)
        literals.include?('true') && literals.include?('false')
      end

      # True if the type is one of the literal types, +true+ or +false+.
      #
      # @param type [Concrete, Path, Token]
      # @return [Boolean]
      def boolean_literal? type
        return false unless type.respond_to?(:params)

        type.params.empty? && %w[true false].include?(type.to_s)
      end

      def to_s
        types.join(' | ')
      end

      def to_s_for_complex_type
        types.map(&:to_s_for_complex_type).join(', ')
      end

      # The methods that might be reachable on a value of this typeset,
      # pooled from its members: a union's value is one of them, and an
      # intersection's value is all of them at once.
      #
      # @param api_map [ApiMap]
      # @return [Array<Pin::Method>]
      def reachable_methods api_map
        types.flat_map { |type| type.reachable_methods(api_map) }.uniq
      end

      # Each member's, in order, duplicates kept.
      #
      # @param api_map [ApiMap]
      # @return [Array<Pin::Base>]
      def definition_pins api_map
        types.flat_map { |type| type.definition_pins(api_map) }
      end

      # The constants that might be reachable on a value of this typeset,
      # pooled from its members like reachable_methods.
      #
      # @param api_map [ApiMap]
      # @param context [String]
      # @param gates [Array<String>]
      # @return [Array<Pin::Constant, Pin::Namespace>]
      def reachable_constants api_map, context, *gates
        types.flat_map { |type| type.reachable_constants(api_map, context, *gates) }.uniq
      end

      # The method stacks for +method_name+ of each member, concatenated,
      # so precedence orders each member's run; empty when a member does
      # not resolve it and ApiMap#loose_unions is off.
      #
      # @param api_map [ApiMap]
      # @param method_name [String]
      # @return [Array<Pin::Method>]
      def reachable_method_stack api_map, method_name
        stacks = types.map { |type| type.reachable_method_stack(api_map, method_name) }
        return [] if !api_map.loose_unions && stacks.any?(&:empty?)

        # @param pin [Pin::Base]
        stacks.flatten.uniq { |pin| [pin.path, pin.return_type.rooted_tags] }
      end

      # The union of what a call to +method_name+ returns on each member that
      # resolves it; undefined if the call is undefined on any of them.
      # Undefined, without yielding, when no member resolves +method_name+, or
      # when one does not and ApiMap#loose_unions is off.
      #
      # @param method_name [String]
      # @param api_map [ApiMap]
      # @yieldparam candidate_receiver [Concrete]
      # @yieldparam method_pin [Pin::Method]
      # @yieldreturn [Type]
      # @return [Type]
      def call_return_type method_name, api_map, &return_type_on
        # each member yields only if it resolves the method; hold the block
        # until every member has been asked
        calls = types.filter_map do |type|
          call = nil
          type.call_return_type(method_name, api_map) do |receiver, method_pin|
            call = -> { return_type_on.call(receiver, method_pin) }
            UNDEFINED
          end
          call
        end
        return UNDEFINED if calls.empty?
        return UNDEFINED if !api_map.loose_unions && calls.length < types.length

        results = calls.map(&:call)
        return UNDEFINED if results.any?(&:undefined?)

        Typeset.new(results).order_nil_last
      end

      # Pairs this typeset up with another type member by member, yields
      # each pair, and reassembles the results into one typeset.
      #
      # @param other [Type]
      # @yieldparam mine [Type]
      # @yieldparam theirs [Type]
      # @yieldreturn [Type]
      # @return [Typeset]
      def combine_via(other, &)
        theirs = other.is_a?(Typeset) ? other.types : [other]
        # @param members [Array<Type>]
        gather = ->(members) { members.length == 1 ? members.fetch(0) : Typeset.new(members) }
        key = lambda(&:to_s)
        Typeset.new(Pairing.combine_members(types, theirs, gather, key, &))
      end

      # Moves nil members to the end by convention; the other members keep
      # their order.
      #
      # @return [Typeset]
      def order_nil_last
        nils, rest = types.partition(&:nullable?)
        Typeset.new(rest + nils)
      end

      # @param enclosing [String]
      # @return [Typeset]
      def self_for enclosing
        Typeset.new(types.map { |type| type.self_for(enclosing) })
      end

      # @return [self]
      def to_typedef_typeset
        self
      end

      def undefined?
        to_s == 'undefined'
      end

      def defined?
        !undefined?
      end

      private

      def reduce!
        types.uniq!(&:to_s)
        return unless boolean_literals?

        types.reject! { |type| boolean_literal?(type) }
        types.push BOOLEAN
      end
    end

    # The type used to reduce literal +true+ and +false+ types.
    Typeset::BOOLEAN = Concrete.new('Boolean')
    Typeset::UNDEFINED = Typeset.new([Concrete::UNDEFINED])
  end
end
