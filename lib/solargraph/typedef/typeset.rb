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
        return {} unless generic? && typeset.is_a?(Typeset)
        extracted = {}
        types.each.with_index { |type, idx| extracted.merge! type.extract_generics(typeset.types[idx]) }
        extracted
      end

      def resolve_rooted api_map, gates
        Typeset.new(types.map { |type| type.resolve_rooted(api_map, gates) })
      end

      def generic?
        types.any?(&:generic?)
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

      # The methods of any visibility that a value of this union might
      # respond to: those of every type in the union. A pin several types
      # share may repeat.
      #
      # @param api_map [ApiMap]
      # @return [Array<Pin::Method>]
      def reachable_methods api_map
        types.flat_map { |type| type.reachable_methods(api_map) }
      end

      # @param api_map [ApiMap]
      # @param self_type [ComplexType, ComplexType::UniqueType]
      # @param self_receiver [Boolean]
      # @return [Hash{String => Set<Pin::Method>}]
      def callable_methods api_map, self_type, self_receiver:
        types.map { |type| type.callable_methods(api_map, self_type, self_receiver: self_receiver) }
             # @sg-ignore https://github.com/castwide/solargraph/pull/1326
             .reduce({}) { |all, one| all.merge(one) { |_name, mine, theirs| mine | theirs } }
      end

      # The definition pins of every type in the union.
      #
      # @param api_map [ApiMap]
      # @return [Set<Pin::Base>]
      def definition_pins api_map
        Set.new(types.flat_map { |type| type.definition_pins(api_map).to_a })
      end

      # The constants of every type in the union; one several types share
      # may repeat.
      #
      # @param api_map [ApiMap]
      # @param context [String]
      # @param gates [Array<String>]
      # @return [Array<Pin::Constant, Pin::Namespace>]
      def reachable_constants api_map, context, *gates
        types.flat_map { |type| type.reachable_constants(api_map, context, *gates) }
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
    Typeset::BOOLEAN = Concrete.new(Typedef.tokenize('Boolean'))
    Typeset::UNDEFINED = Typeset.new([Concrete::UNDEFINED])
  end
end
