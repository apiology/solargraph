# frozen_string_literal: true

module Solargraph
  class ComplexType
    class UniqueType
      # The type of a hash literal whose keys are all literal values,
      # e.g. `{ name: 'web', port: 80 }`. It is the Hash type the literal
      # infers anywhere else, and also keeps each key's value type, so
      # that an RBS record expected in its place can check it field by
      # field.
      class HashLiteral < UniqueType
        # @return [::Hash{::Symbol, ::String, ::Integer, Boolean => ComplexType}] each key's value type, in literal order
        attr_reader :fields

        # @param hash_type [UniqueType] the Hash type the literal infers
        # @param fields [::Hash{::Symbol, ::String, ::Integer, Boolean => ComplexType}] each key's value type
        def initialize hash_type, fields
          super(hash_type.name, hash_type.key_types, hash_type.subtypes,
                rooted: hash_type.rooted?, parameters_type: hash_type.parameters_type)
          @fields = fields
        end

        # Keeps the fields through #qualify, #self_to_type and the other
        # transforms that rebuild a type, unless the type is renamed.
        #
        # @param new_name [String, nil]
        # @param make_rooted [Boolean, nil]
        # @param new_key_types [Array<UniqueType>, nil]
        # @param new_subtypes [Array<UniqueType>, nil]
        # @return [self]
        def recreate new_name: nil, make_rooted: nil, new_key_types: nil, new_subtypes: nil
          type = super
          return type unless type.name == name

          HashLiteral.new(type, fields)
        end

        # @param other [Object]
        def eql? other
          super && other.is_a?(HashLiteral) && fields == other.fields
        end

        def hash
          [super, fields].hash
        end
      end
    end
  end
end
