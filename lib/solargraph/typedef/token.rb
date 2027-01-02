# frozen_string_literal: true

module Solargraph
  module Typedef
    class Token
      RESERVED_NAMES = %w[nil undefined Tuple].freeze

      attr_reader :name

      # @param name [String]
      def initialize name
        @name = name
      end

      def expand named_values
        return self unless named_values[name]
        if name == 'self' && named_values[name].is_a?(Typedef::Typeset)
          Typedef::Typeset.new(named_values[name].types.map do |type|
            if %w[Class Module].include?(type.base.name)
              if type.params.empty?
                Typeset::UNDEFINED
              else
                Typedef::Typeset.new(type.params)
              end
            else
              Typedef.tokenize(type)
            end
          end)
        else
          Typedef.tokenize(named_values[name])
        end
      end

      def resolve_rooted api_map, gates
        self
      end

      def resolved?
        RESERVED_NAMES.include?(name)
      end

      # @return [Boolean]
      def nil_type?
        name == 'nil'
      end

      # @return [Boolean]
      def void?
        name == 'void'
      end

      # Whether this is a duck type such as #to_s, which names a method
      # rather than a class.
      #
      # @return [Boolean]
      def duck_type?
        name.start_with?('#')
      end

      # Whether this is Tuple, as ComplexType#to_typedef_typeset names a
      # fixed-parameter Array(...).
      #
      # @return [Boolean]
      def tuple?
        name == 'Tuple'
      end

      # The namespace whose methods, constants and definition a value of
      # this type has: NilClass for nil, Object for a duck type and Array
      # for a tuple.
      #
      # @return [String]
      def namespace
        return 'NilClass' if nil_type?
        return 'Object' if duck_type?
        return 'Array' if tuple?

        name
      end

      def expanded?
        RESERVED_NAMES.include?(name)
      end

      def generic?
        name.start_with?('generic<')
      end

      def extract_generics token
        return unless generic?
        { name => token }
      end

      def to_s
        name
      end

      def to_s_for_complex_type
        to_s
      end
    end
  end
end
