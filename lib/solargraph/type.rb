# frozen_string_literal: true

module Solargraph
  # Shared interface for the kinds of type data: a single type
  # (Typedef::Concrete) and a union of types (Typedef::Typeset). A new
  # kind subclasses Type and works at every call site written against it.
  #
  # spec/type_contract_spec.rb checks that each implementation defines
  # every method below.
  #
  # Typedef::Path and Typedef::Token sit outside this hierarchy: they're
  # the leaf tokens a Typedef::Concrete's base and params are built from,
  # with their own narrower protocol.
  #
  # rooted?, resolved? and expanded? hold only if every element does,
  # recursively.
  #
  # @abstract
  # rubocop:disable Lint/EmptyClass
  # Only @!method declarations, which define no methods.
  class Type
    # rubocop:enable Lint/EmptyClass
    # @!method expand(named_values)
    #   @abstract
    #   Substitute named generic tokens with concrete values throughout
    #   this element's structure.
    #   @param named_values [Hash]
    #   @return [Type]

    # @!method resolve_rooted(api_map, gates)
    #   @abstract
    #   @param api_map [ApiMap]
    #   @param gates [Array<String>]
    #   @return [Type]

    # @!method extract_generics(other)
    #   @abstract
    #   Structurally match against another element of the same shape,
    #   collecting generic parameter bindings.
    #   @param other [Type, nil]
    #   @return [Hash]

    # @!method flat_types
    #   @abstract
    #   @return [Array<Typedef::Concrete>]

    # @!method to_complex_type
    #   @abstract
    #   @return [ComplexType]

    # @!method to_s
    #   @abstract
    #   @return [String]

    # @!method to_s_for_complex_type
    #   @abstract
    #   @return [String]

    # @!method rooted?
    #   @abstract
    #   @return [Boolean]

    # @!method resolved?
    #   @abstract
    #   @return [Boolean]

    # @!method expanded?
    #   @abstract
    #   @return [Boolean]

    # @!method nullable?
    #   @abstract
    #   @return [Boolean]

    # @!method generic?
    #   @abstract
    #   @return [Boolean]

    # @!method undefined?
    #   @abstract
    #   @return [Boolean]

    # @!method defined?
    #   @abstract
    #   @return [Boolean]

    # @!method combine_via(other, &block)
    #   @abstract
    #   Merges the type you call this method on with +other+, with the
    #   block deciding the merged type for each pair drawn from the two.
    #
    #   If either side is a single type, the two whole types make the one
    #   pair. Otherwise the types of the two unions (a ComplexType's
    #   @items, a Typeset's #types) that both have pair up first, and the
    #   rest pair in order.
    #
    #   @param other [Type]
    #   @yieldparam mine [Type] one type, or several gathered into one,
    #     from the type you call this method on
    #   @yieldparam theirs [Type] its counterpart from +other+
    #   @yieldreturn [Type] the merged type for that pair
    #   @return [Type] the union of the block's results and any types
    #     left unpaired

    # @!method self_for(enclosing)
    #   The type with self in place of +enclosing+ wherever this type, or
    #   a type in its union, names it: the inverse of #self_to_type. Type
    #   parameters are not visited.
    #
    #   @param enclosing [String] the rooted tag of the class self stands
    #     for, e.g. '::Foo'
    #   @return [Type]
  end
end
