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

    # @!method reachable_methods(api_map)
    #   @abstract
    #   The methods, of any visibility, that a value of this type has:
    #   for a Foo, Foo's instance methods; for a Class<Foo>, Foo's class
    #   methods. They come in the order Ruby looks them up, so for each
    #   name the first is the one a call runs. For a union, each type's
    #   methods in turn, the first type's first; a method several types
    #   share may repeat. #callable_methods narrows them to those
    #   a given call may use.
    #
    #   @param api_map [ApiMap]
    #   @return [Array<Pin::Method>] empty for undefined or void

    # @!method callable_methods(api_map, self_type, self_receiver:)
    #   @abstract
    #   The methods that a call made where self is +self_type+ may make on
    #   a value of this type, by name, each with the definition the call
    #   runs. For a union, each name with the definitions from every type
    #   that has one.
    #
    #   @param api_map [ApiMap]
    #   @param self_type [ComplexType, ComplexType::UniqueType] What self is where the call is made
    #   @param self_receiver [Boolean] True when the receiver is self
    #   @return [Hash{String => Set<Pin::Method>}] names in the order Ruby
    #     looks them up

    # @!method definition_pins(api_map)
    #   @abstract
    #   The pins of the namespace that go-to-type-definition opens for a
    #   value of this type. Both Foo and Class<Foo> open Foo.
    #
    #   @param api_map [ApiMap]
    #   @return [Set<Pin::Base>] for a union, the pins of every type in it

    # @!method reachable_constants(api_map, context, *gates)
    #   @abstract
    #   The constants reachable as `Foo::NAME`, where Foo is the namespace
    #   of this type. Both Foo and Class<Foo> give the constants of Foo.
    #   For a union, the constants of every type in it.
    #
    #   @param api_map [ApiMap]
    #   @param context [String] The namespace the lookup happens from
    #   @param gates [Array<String>]
    #   @return [Array<Pin::Constant, Pin::Namespace>]
  end
end
