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

    # @!method qualify_parts(&block)
    #   @abstract
    #   This type with each member's name replaced, rooted, by the fully
    #   qualified name the block gives for it. A union (ComplexType,
    #   Typedef::Typeset) has the types it joins as members; a single type
    #   (ComplexType::UniqueType, Typedef::Concrete) is its own one member.
    #   Type parameters are left as written.
    #
    #   Members whose name is known not to be a constant (self, nil,
    #   literals, void, generics, duck types, interfaces, Boolean) are
    #   kept and not yielded.
    #
    #   @yieldparam name [String] a member's name as written, with a
    #     leading :: when rooted; it may name no constant at all
    #   @yieldreturn [String, nil] the fully qualified name, without a
    #     leading ::, or nil when it does not resolve
    #   @return [Type, nil] the rebuilt type; nil if the block returns nil
    #     for any name or any member is undefined
  end
end
