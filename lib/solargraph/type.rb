# frozen_string_literal: true

module Solargraph
  # The interface every type value in Solargraph implements: a single
  # type (Typedef::Concrete) or a set of types combined
  # (Typedef::Typeset). Code that accepts or returns a type of any kind
  # writes [Type].
  #
  # ComplexType (a union) and ComplexType::UniqueType (one member of it)
  # are the implementation lib/ runs on today, so they subclass Type too
  # while callers move to it. spec/type_contract_spec.rb lists, per
  # class, the methods below each implementation does not define yet.
  #
  # Typedef::Path and Typedef::Token, the names a Typedef::Concrete is
  # built from, are not types, but they answer the methods Concrete
  # recurses into its parts with, such as #any_generic? and #expand.
  #
  # @abstract Type implements none of the methods below.
  # rubocop:disable Lint/EmptyClass
  # Only @!method declarations, which define no methods.
  class Type
    # rubocop:enable Lint/EmptyClass
    # @!method expand(named_values)
    #   @abstract
    #   The type you call this method on, with each placeholder named in
    #   +named_values+ replaced by its value.
    #
    #   Typedef::Concrete also replaces placeholders inside type
    #   parameters; ComplexType replaces only top-level members, matched
    #   by name. When 'self' maps to a typeset, its Class<Foo> members
    #   stand in as Foo.
    #
    #   @param named_values [Hash] placeholder name ('self',
    #     'generic<T>') => replacement, e.g. what #extract_generics returns
    #   @return [Type]

    # @!method resolve_rooted(api_map, gates)
    #   @abstract
    #   The type you call this method on, with each unrooted constant name,
    #   type parameters included, qualified from +gates+.
    #
    #   A qualified name is rooted only when +api_map+ has a pin at its
    #   path. Unlike #qualify, a name that does not qualify is kept as
    #   written rather than made undefined.
    #
    #   @param api_map [ApiMap]
    #   @param gates [Array<String>] the namespaces a relative name is
    #     looked up from
    #   @return [Type]

    # @!method extract_generics(other)
    #   @abstract
    #   The values of the generic placeholders in the type you call this
    #   method on, found by matching it position by position against
    #   +other+: {'generic<T>' => String} for Array<generic<T>> against
    #   Array<String>.
    #
    #   @param other [Type, nil] a type of the same shape, e.g. an
    #     argument's type matched against a parameter's
    #   @return [Hash] placeholder name => what +other+ has in its place;
    #     empty when there are no placeholders or +other+ is not the same
    #     kind of type

    # @!method flat_types
    #   @abstract
    #   Every Typedef::Concrete member of the type, with nested typesets
    #   flattened; a Concrete gives itself, not its parameters.
    #
    #   @return [Array<Typedef::Concrete>]

    # @!method to_complex_type
    #   @abstract
    #   The type converted to a ComplexType; a Concrete ComplexType cannot
    #   parse becomes undefined.
    #
    #   @return [ComplexType]

    # @!method to_s
    #   @abstract
    #   The type for display: YARD tag text for ComplexType, the same as
    #   #tags; RBS-like text for the Typedef classes, e.g.
    #   Array[String] | nil.
    #
    #   @return [String]

    # @!method to_s_for_complex_type
    #   @abstract
    #   The type as YARD tag text that ComplexType.parse reads, with a
    #   leading :: on rooted names.
    #
    #   @return [String]

    # @!method rooted?
    #   @abstract
    #   Whether each constant name in the type is rooted (::Foo).
    #
    #   ComplexType checks top-level members only (see #all_rooted?);
    #   Typedef::Concrete checks type parameters too. Names that cannot be
    #   rooted, such as nil, self and generics, count as rooted.
    #
    #   @return [Boolean]

    # @!method resolved?
    #   @abstract
    #   Whether every name in the type, type parameters included, is
    #   resolved: each constant name rooted, and each other name nil,
    #   undefined or Tuple. self, generics and literals count as
    #   unresolved.
    #
    #   @return [Boolean]

    # @!method expanded?
    #   @abstract
    #   Whether no placeholder is left for #expand to replace: every
    #   non-constant name in the type, type parameters included, is nil,
    #   undefined or Tuple. self, generics and literals count as
    #   unexpanded.
    #
    #   @return [Boolean]

    # @!method nullable?
    #   @abstract
    #   Whether a value of the type could be nil: whether any member is
    #   nil. See #nil_type? for nil alone.
    #
    #   self is not nil until #self_to_type replaces it.
    #
    #   @return [Boolean]

    # @!method any_generic?
    #   @abstract
    #   Whether any immediate member of the type contains a generic
    #   placeholder (generic<T>) anywhere inside it.
    #
    #   A single type is one member, so for it this method and
    #   #all_generic? agree.
    #
    #   @return [Boolean]

    # @!method all_generic?
    #   @abstract
    #   Whether every immediate member of the type contains a generic
    #   placeholder (generic<T>) anywhere inside it.
    #
    #   "All" counts members, as in #any_generic?, not levels of nesting
    #   as in #all_rooted?. A single type is one member, so for it this
    #   method and #any_generic? agree.
    #
    #   @return [Boolean]

    # @!method undefined?
    #   @abstract
    #   Whether the type is unknown: the undefined type. A ComplexType
    #   with any undefined member is undefined as a whole.
    #
    #   @return [Boolean]

    # @!method defined?
    #   @abstract
    #   The opposite of #undefined?.
    #
    #   @return [Boolean]

    # @!method reachable_methods(api_map)
    #   @abstract
    #   Every method that might be callable on a value of the type you
    #   call this method on, of any visibility; for a union, every
    #   member's methods, pooled.
    #
    #   @param api_map [ApiMap]
    #   @return [Array<Pin::Method>] Foo's class methods for Class<Foo>;
    #     empty for undefined and void

    # @!method definition_pins(api_map)
    #   @abstract
    #   The pins of the namespace that go-to-type-definition jumps to from
    #   a value of the type you call this method on: Foo's for Foo and
    #   Class<Foo> alike.
    #
    #   @param api_map [ApiMap]
    #   @return [Array<Pin::Base>] for a union, each member's pins in
    #     order, duplicates kept

    # @!method reachable_constants(api_map, context, *gates)
    #   @abstract
    #   Every constant reachable as `Foo::NAME`, where Foo is the
    #   namespace of the type you call this method on: Foo's constants for
    #   Foo and Class<Foo> alike; for a union, every member's, pooled.
    #
    #   @param api_map [ApiMap]
    #   @param context [String] The namespace the lookup happens from
    #   @param gates [Array<String>]
    #   @return [Array<Pin::Constant, Pin::Namespace>]

    # @!method reachable_instance_variables(api_map, name = nil)
    #   @abstract
    #   Every instance variable visible from code whose self is a value
    #   of the type you call this method on: Foo's instance-level ones for
    #   Foo, its class-level ones for Class<Foo>.
    #
    #   @param api_map [ApiMap]
    #   @param name [String, nil] Only instance variables with this name
    #   @return [Array<Pin::InstanceVariable>]

    # @!method destructured_type(api_map, position)
    #   @abstract
    #   In `a, b = value`, with value of the type you call this method on,
    #   the type of the variable at +position+: 0 for a, 1 for b.
    #
    #   Ruby splats a value that responds to to_ary; otherwise a gets the
    #   whole value and b gets nil. A union destructures member by member.
    #
    #   @param api_map [ApiMap]
    #   @param position [Integer]
    #   @return [Type] undefined when the value's type is undefined or
    #     generic

    # @!method reachable_method_stack(api_map, method_name)
    #   @abstract
    #   Every definition of +method_name+ reachable on a value of the type
    #   you call this method on, of any visibility, highest precedence
    #   first.
    #
    #   @param api_map [ApiMap]
    #   @param method_name [String]
    #   @return [Array<Pin::Method>] for a union, each member's
    #     definitions in member order. Empty when none is found, or, for a
    #     union with ApiMap#loose_unions off, when any member lacks one.

    # @!method call_return_type(method_name, api_map, &return_type_on)
    #   @abstract
    #   The return type of calling +method_name+ on an object (the
    #   receiver) of the type you call this method on.
    #
    #   That receiver type may be built from several candidate receiver
    #   types, e.g. a union's members. This method yields each candidate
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
    #     if any member lacks it.

    # @!method qualify_parts(&block)
    #   @abstract
    #   The type you call this method on, with each member's constant name
    #   replaced by the fully qualified name the block gives for it,
    #   rooted.
    #
    #   Members whose name is known not to be a constant (self, nil,
    #   literals, void, generics, duck types, interfaces, Boolean) are
    #   kept and not yielded. Type parameters are not visited.
    #
    #   @yieldparam name [String] a member's name as written, with a
    #     leading :: when rooted; it may name no constant at all
    #   @yieldreturn [String, nil] the fully qualified name, without a
    #     leading ::, or nil when it does not resolve
    #   @return [Type, nil] the rebuilt type; nil if the block returns nil
    #     for any name or any member is undefined

    # @!method combine_via(other, &block)
    #   @abstract
    #   Merges the type you call this method on with +other+, with the
    #   block deciding each pair of members.
    #
    #   If either side is a single type, the two whole types make the one
    #   pair. Otherwise members both sides have pair up first, and the
    #   rest pair in order.
    #
    #   @param other [Type]
    #   @yieldparam mine [Type] a member, or several gathered into one
    #     type, from the type you call this method on
    #   @yieldparam theirs [Type] its counterpart from +other+
    #   @yieldreturn [Type] the merged type for that pair
    #   @return [Type] the union of the block's results and any members
    #     left unpaired

    # @!method order_nil_last
    #   @abstract
    #   The type with any nil members moved to the end, the others kept in
    #   order.
    #
    #   A union means the same in any order, so this method changes only
    #   how it renders and which member ComplexType delegates to.
    #
    #   @return [Type]

    # @!method ==(other)
    #   @abstract
    #   Whether +other+ is the same class of type with equal members in
    #   the same order. Rooting counts: ::Foo is not Foo.
    #
    #   @param other [Object]
    #   @return [Boolean]

    # @!method eql?(other)
    #   @abstract
    #   The same as #==.
    #
    #   @param other [Object]
    #   @return [Boolean]

    # @!method hash
    #   @abstract
    #   A hash code consistent with #eql?.
    #
    #   @return [Integer]

    # @!method all_rooted?
    #   @abstract
    #   Whether each member's name and the names of its type parameters
    #   are rooted (::Foo); parameters nested deeper are not checked. See
    #   #rooted? for top-level names alone.
    #
    #   @return [Boolean]

    # @!method conforms_to?(api_map, expected, situation, rules = [], variance: erased_variance(situation))
    #   @abstract
    #   Whether a value of the type you call this method on (the inferred
    #   type) can be used where +expected+ is required.
    #
    #   Every inferred member must match some member of +expected+.
    #
    #   @param api_map [ApiMap]
    #   @param expected [Type]
    #   @param situation [:method_call, :return_type, :assignment] where
    #     the value is used: as an argument, a return value or an
    #     assigned value
    #   @param rules [Array<:allow_subtype_skew, :allow_empty_params, :allow_reverse_match, :allow_any_match, :allow_undefined, :allow_unresolved_generic, :allow_unmatched_interface>]
    #     each relaxes the check: subtype_skew ignores +expected+'s type
    #     parameters; empty_params lets a type without parameters match
    #     one with them; reverse_match also accepts +expected+ conforming
    #     to the inferred type; any_match needs only one inferred member
    #     to match; undefined lets an undefined type or type parameter
    #     match anything;
    #     unresolved_generic lets generic parameters match;
    #     unmatched_interface lets an RBS interface match.
    #   @param variance [:invariant, :covariant, :contravariant]
    #     covariant accepts a subtype of +expected+, contravariant a
    #     supertype, invariant only the same name
    #   @return [Boolean]

    # @!method erased_variance(situation = :method_call)
    #   @abstract
    #   Variance of the type ignoring any type parameters.
    #
    #   @param situation [:method_call, :return_type, :assignment]
    #   @return [Symbol] :covariant, whatever the situation

    # @!method erased_version_of?(other)
    #   @abstract
    #   Whether the type you call this method on is +other+ with its type
    #   parameters left off or undefined: Array for Array<String>.
    #
    #   Only names are compared, and both types must be single types.
    #
    #   @param other [Type]
    #   @return [Boolean]

    # @!method nil_type?
    #   @abstract
    #   Whether the type is nil and nothing else; see #nullable? for a
    #   type that merely allows nil.
    #
    #   @return [Boolean]

    # @!method qualify(api_map, *gates)
    #   @abstract
    #   The type you call this method on, with every constant name, type
    #   parameters included, fully qualified and rooted.
    #
    #   A top-level name that does not resolve makes the whole type
    #   undefined; one in a type parameter becomes undefined in place.
    #   Boolean, generics, duck types, nil and void are kept.
    #
    #   @param api_map [ApiMap]
    #   @param gates [Array<String>] The namespaces from which to resolve names
    #   @return [Type]

    # @!method reduce_class_type
    #   @abstract
    #   The instance type a class-object type stands for: Foo for
    #   Class<Foo> or Module<Foo>. Other members, and a bare Class, are
    #   kept.
    #
    #   @return [Type]

    # @!method resolve_generics(definitions, context_type)
    #   @abstract
    #   The type you call this method on, with the generic placeholders
    #   +definitions+ declares replaced by the type arguments of
    #   +context_type+: String for Array's generic<Elem> on Array<String>.
    #
    #   @param definitions [Pin::Namespace, Pin::Method, nil] the class or
    #     module declaring the generics; for a method, whose generics bind
    #     per call through #resolve_generics_from_context, or for nil,
    #     nothing changes
    #   @param context_type [Type] the receiver type, which supplies the
    #     type arguments
    #   @return [Type] each generic bound by its position in
    #     +definitions+: with hash parameters ({K => V}), the first to the
    #     key types and the second to the value types; otherwise the first
    #     to all the parameters. Any other, or one with no parameter to
    #     bind to, becomes undefined. Undeclared placeholders are kept.

    # @!method resolve_generics_from_context(generics_to_resolve, context_type, resolved_generic_values: {})
    #   @abstract
    #   The type you call this method on, with the generics named in
    #   +generics_to_resolve+ bound by matching it, position by position,
    #   against +context_type+, and replaced.
    #
    #   @param generics_to_resolve [Enumerable<String>] generic names,
    #     e.g. T for generic<T>
    #   @param context_type [Type, nil] the type actually seen there, e.g.
    #     an argument's type for a parameter's; nil binds nothing new
    #   @param resolved_generic_values [Hash{String => Type}] Added to as types are encountered or resolved;
    #     a binding already there wins over a new one
    #   @return [Type] an unbound generic is kept

    # @!method rooted_tags
    #   @abstract
    #   Like #tags, with a leading :: on each rooted name, type parameters
    #   included.
    #
    #   @return [String]

    # @!method rooted_tags_array
    #   @abstract
    #   One rooted tag per top-level union member, for a YARD tag's
    #   types list; unions nested in a member stay inside its tag.
    #
    #   @return [Array<String>]

    # @!method selfy?
    #   @abstract
    #   Whether self appears anywhere in the type, type parameters
    #   included.
    #
    #   @return [Boolean]

    # @!method tags
    #   @abstract
    #   The type as YARD tag text, members joined by ', ', with no leading
    #   :: even on rooted names; see #rooted_tags.
    #
    #   @return [String]

    # @!method to_rbs
    #   @abstract
    #   The type in RBS syntax; undefined and duck types become untyped.
    #
    #   @return [String]

    # @!method to_typedef_typeset
    #   @abstract
    #   The type in the Typedef engine's form.
    #
    #   @return [Typedef::Concrete, Typedef::Typeset]

    # @!method transform(new_name = nil, &transform_type)
    #   @abstract
    #   The type you call this method on, rebuilt bottom-up: the block
    #   replaces each member, type parameters before the type holding
    #   them.
    #
    #   A generic placeholder's parameter (T in generic<T>) is not
    #   visited.
    #
    #   @param new_name [String, nil] a new name for each top-level
    #     member, without a leading ::; nil keeps the names
    #   @yieldparam t [ComplexType::UniqueType] a member, its type
    #     parameters already transformed
    #   @yieldreturn [ComplexType::UniqueType] its replacement
    #   @return [Type]

    # @!method void?
    #   @abstract
    #   Whether a value of the type may be void, leaving nothing usable to
    #   say about it: whether any member is void.
    #
    #   @return [Boolean]

    # @!method self_to_type(dst)
    #   @abstract
    #   The type with each self, type parameters included, replaced by the
    #   instance type of +dst+.
    #
    #   @param dst [Type] the type self stands for, e.g. the receiver;
    #     Class<Foo> puts Foo in place of self
    #   @return [Type]

    # @!method self_for(enclosing)
    #   The type with each member naming +enclosing+ replaced by self:
    #   the inverse of #self_to_type. Type parameters are not visited.
    #
    #   @param enclosing [String] the rooted tag of the class self stands
    #     for, e.g. '::Foo'
    #   @return [Type]

    # @!method without_nil
    #   @abstract
    #   The type with its nil members removed.
    #
    #   @return [Type] the undefined type when only nil was there

    # @!method downcast_to_literal_if_possible
    #   @abstract
    #   Meant to turn ::TrueClass, ::FalseClass and ::NilClass into the
    #   literals true, false and nil; ComplexType and UniqueType return
    #   the type unchanged, since that downcast is disabled.
    #
    #   @return [Type]
  end
end
