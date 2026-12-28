# frozen_string_literal: true

module Solargraph
  # Shared interface for the kinds of type data: a single type
  # (Typedef::Concrete) and a union of types (Typedef::Typeset). A new
  # kind subclasses Type and works at every call site written against it.
  #
  # The types a union joins are its members: Typeset#types, or the
  # UniqueTypes of a ComplexType.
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

    # @!method reachable_methods(api_map)
    #   @abstract
    #   The methods of any visibility that a value of this type might
    #   respond to. For a union, the methods of all its members.
    #
    #   @param api_map [ApiMap]
    #   @return [Array<Pin::Method>] the class methods of Foo for
    #     Class<Foo>; none for undefined or void

    # @!method definition_pins(api_map)
    #   @abstract
    #   The pins of the namespace that go-to-type-definition opens for a
    #   value of this type. Both Foo and Class<Foo> open Foo.
    #
    #   @param api_map [ApiMap]
    #   @return [Array<Pin::Base>] for a union, the pins of each member in
    #     the order the union lists them, with duplicates kept

    # @!method reachable_constants(api_map, context, *gates)
    #   @abstract
    #   The constants reachable as `Foo::NAME`, where Foo is the namespace
    #   of this type. Both Foo and Class<Foo> give the constants of Foo.
    #   For a union, the constants of all its members.
    #
    #   @param api_map [ApiMap]
    #   @param context [String] The namespace the lookup happens from
    #   @param gates [Array<String>]
    #   @return [Array<Pin::Constant, Pin::Namespace>]
  end
end
