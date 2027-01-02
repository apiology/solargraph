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
    #   Replace each relative name with the fully qualified name the gates
    #   find for it, keeping any name they don't find.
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
    #   The member types of a union, or a single type on its own.
    #   @return [Array<Typedef::Concrete>]

    # @!method to_complex_type
    #   @abstract
    #   The same type as a ComplexType, for code outside Typedef.
    #   @return [ComplexType]

    # @!method to_s
    #   @abstract
    #   Readable form, such as +Array[String] | nil+.
    #   @return [String]

    # @!method to_s_for_complex_type
    #   @abstract
    #   YARD-style form that ComplexType can parse, such as
    #   +Array<::String>, nil+.
    #   @return [String]

    # @!method rooted?
    #   @abstract
    #   True if every name is fully qualified: +::Foo+ is, +Foo+ isn't.
    #   @return [Boolean]

    # @!method resolved?
    #   @abstract
    #   True if every path is rooted and no generic or other placeholder
    #   token, such as +self+, is left.
    #   @return [Boolean]

    # @!method expanded?
    #   @abstract
    #   True if no placeholder, such as +self+ or +generic<T>+, is left for
    #   #expand to replace. +Foo+ is expanded even though it isn't rooted.
    #   @return [Boolean]

    # @!method nullable?
    #   @abstract
    #   True if nil is the type or a member of the union, but not if only
    #   a type parameter allows nil.
    #   @return [Boolean]

    # @!method generic?
    #   @abstract
    #   True if a generic token appears anywhere, type parameters included.
    #   @return [Boolean]

    # @!method undefined?
    #   @abstract
    #   True only for +undefined+, an unknown type that matches any other
    #   type, like +Any+ in other type systems.
    #   @return [Boolean]

    # @!method defined?
    #   @abstract
    #   True for every type but +undefined+, including ones that aren't
    #   rooted or expanded, such as +Foo+ and +self+.
    #   @return [Boolean]

    # @!method call_return_type(method_name, api_map, &return_type_on)
    #   @abstract
    #   The return type of calling +method_name+ on an object (the
    #   receiver) of the type you call this method on.
    #
    #   That receiver type may be built from several candidate receiver
    #   types, e.g. each type in a union, or each class a constant names
    #   (A and B for Foo, given `Foo = rand > 0.5 ? A : B`). This method
    #   yields each candidate that defines +method_name+ to the block,
    #   which knows the call's arguments and resolves the candidate's
    #   return type.
    #
    #   @param method_name [String]
    #   @param api_map [ApiMap]
    #   @yieldparam candidate_receiver [Type] one candidate receiver
    #     type; the type of +self+ inside +method_pin+
    #   @yieldparam method_pin [Pin::Method] the definition of
    #     +method_name+ the call runs on that candidate. It covers every
    #     overload; pick the signature the arguments match.
    #   @yieldreturn [Type] what +method_name+ returns on that candidate
    #   @return [Type] what +method_name+ returns on the receiver. The
    #     undefined type, without yielding, if no candidate defines
    #     +method_name+, or, for a union with ApiMap#loose_unions off,
    #     if any of its types lacks it.

    # @!method order_nil_last
    #   @abstract
    #   The type with nil moved to the end of a union's types, the others
    #   kept in order; a single type comes back unchanged.
    #
    #   A union means the same in any order, so this method changes only
    #   how it renders and which of @items ComplexType delegates to.
    #
    #   @return [Type]
  end
end
