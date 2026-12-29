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

    # @!method reachable_method_stack(api_map, method_name)
    #   @abstract
    #   Every definition of +method_name+ reachable on a value of this
    #   type, of any visibility. For a single type, in method lookup order
    #   (prepended modules, the class, included modules, then
    #   superclasses): a call runs the first, and callers that need a
    #   @param or @return tag or an RBS `| ...` overload it lacks take
    #   them from the nearest later one. A union has no one definition a
    #   call runs, so its order is unspecified; use #call_return_type for
    #   the definition a call on each type in it runs.
    #
    #   @param api_map [ApiMap]
    #   @param method_name [String]
    #   @return [Array<Pin::Method>] empty when none is found, or, for a
    #     union with ApiMap#loose_unions off, when any type in it lacks one

    # @!method call_return_type(method_name, api_map, &return_type_on)
    #   @abstract
    #   The return type of calling +method_name+ on an object (the
    #   receiver) of the type you call this method on.
    #
    #   That receiver type may be built from several candidate receiver
    #   types, e.g. each type in a union. This method yields each candidate
    #   that defines +method_name+ to the block, which knows the call's
    #   arguments and resolves the candidate's return type.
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

    # @!method order_nil_last
    #   @abstract
    #   The type with nil moved to the end of a union's types, the others
    #   kept in order; a single type comes back unchanged.
    #
    #   A union means the same in any order, so this method changes only
    #   how it renders and which of @items ComplexType delegates to.
    #
    #   @return [Type]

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
