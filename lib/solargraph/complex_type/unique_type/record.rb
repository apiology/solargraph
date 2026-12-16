# frozen_string_literal: true

module Solargraph
  class ComplexType
    class UniqueType
      # A single unique type for a record: a Hash with a fixed set of
      # literal keys, each typed on its own, as in RBS
      # `{ name: String, ?port: Integer }` or YARD
      # `Hash{:name => String; :port => Integer}`, whose keys are all optional.
      #
      # It renders as a YARD tag in the second form and prints back to
      # RBS in the first. Reading a field with a literal key
      # (`record[:port]`) gets that field's own type, nil included when
      # the field is optional, and an unlisted key reads as nil.
      #
      # @see https://github.com/ruby/rbs/blob/master/docs/syntax.md#record-type
      # @sg-ignore https://github.com/castwide/solargraph/pull/1244
      class Record < Solargraph::Type
        include Equality

        # @return [Hash{::Symbol, ::String => ComplexType}] each field's type, in declaration order
        attr_reader :fields

        # @return [Array<::Symbol, ::String>] the keys a record may leave out
        attr_reader :optional_keys

        # @param fields [Hash{::Symbol, ::String => ComplexType}] each field's type, in declaration order
        # @param optional_keys [Array<::Symbol, ::String>] the keys a record may leave out
        # @param written_as_hash [Boolean] true when written as a Hash type, e.g. YARD `Hash{:name => String}`,
        #   not as an RBS record
        # @return [void]
        def initialize fields, optional_keys = [], written_as_hash: false
          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          super()
          @fields = fields
          @optional_keys = optional_keys
          @written_as_hash = written_as_hash
        end

        # @return [Boolean]
        def written_as_hash?
          @written_as_hash
        end

        # @param key [::Symbol, ::String]
        # @return [Boolean]
        def optional? key
          optional_keys.include?(key)
        end

        # The Hash this record describes: its key classes to the union
        # of its field types. Optional fields join the union without
        # nil, as with any key missing from a Hash.
        #
        # @return [UniqueType]
        def hash_type
          @hash_type ||= UniqueType.new('Hash',
                                        fields.keys.map { |key| ComplexType.parse("::#{key.class}") }
                                              .uniq(&:rooted_tags),
                                        fields.values.uniq(&:rooted_tags),
                                        rooted: true, parameters_type: :hash)
        end

        # The Hash of its literal keys to the union of its field types,
        # e.g. `Hash{:name, :port => String, Integer}`.
        #
        # @return [UniqueType]
        def literal_hash_type
          @literal_hash_type ||= UniqueType.new('Hash', fields.keys.map { |key| ComplexType.parse(key_literal(key)) },
                                                fields.values.uniq(&:rooted_tags),
                                                rooted: true, parameters_type: :hash)
        end

        # @return [String]
        def tag
          tags
        end

        # YARD has no syntax for required or optional keys, so neither shows.
        #
        # @return [String] e.g. `Hash{:name => String; :port => Integer}`
        def tags
          "Hash{#{fields.keys.map { |key| "#{key_literal(key)} => #{fields.fetch(key).tags}" }.join('; ')}}"
        end

        # @return [String]
        def rooted_tag
          rooted_tags
        end

        # @return [String] e.g. `::Hash{:name => ::String; :port => ::Integer}`
        def rooted_tags
          "::Hash{#{fields.keys.map { |key| "#{key_literal(key)} => #{fields.fetch(key).rooted_tags}" }.join('; ')}}"
        end

        # @return [String]
        def to_s
          tags
        end

        # @return [String]
        def to_rbs
          field_rbs = fields.keys.map do |key|
            "#{'?' if optional?(key)}#{key_label(key)} #{fields.fetch(key).to_rbs}"
          end
          "{ #{field_rbs.join(', ')} }"
        end

        # @return [Array<Record>]
        def items
          [self]
        end

        # @return [Boolean]
        def undefined?
          false
        end

        # @return [Boolean]
        def void?
          false
        end

        # @return [Boolean]
        def nil_type?
          false
        end

        # @return [Boolean]
        def nullable?
          false
        end

        # @return [Boolean]
        def duck_type?
          false
        end

        # @return [Boolean]
        def literal?
          false
        end

        # @return [Boolean]
        def selfy?
          fields.values.any?(&:selfy?)
        end

        # @return [Boolean]
        def any_generic?
          fields.values.any?(&:any_generic?)
        end

        def all_rooted?
          fields.values.all?(&:all_rooted?)
        end

        # @return [Record]
        def force_rooted
          # @sg-ignore &:method block-pass types a [self] return as the outer receiver
          Record.new(fields.transform_values(&:force_rooted), optional_keys, written_as_hash: written_as_hash?)
        end

        # @param api_map [ApiMap]
        # @param gates [Array<String>]
        # @return [Record]
        def qualify api_map, *gates
          Record.new(fields.transform_values { |type| type.qualify(api_map, *gates) }, optional_keys, written_as_hash: written_as_hash?)
        end

        # @param generics_to_resolve [Enumerable<String>]
        # @param context_type [ComplexType, UniqueType, nil]
        # @param resolved_generic_values [Hash{String => ComplexType, UniqueType}]
        # @return [Record]
        def resolve_generics_from_context generics_to_resolve, context_type, resolved_generic_values: {}
          Record.new(fields.transform_values do |type|
            type.resolve_generics_from_context(generics_to_resolve, context_type,
                                               resolved_generic_values: resolved_generic_values)
          end, optional_keys, written_as_hash: written_as_hash?)
        end

        # @param definitions [Pin::Namespace, Pin::Method]
        # @param context_type [ComplexType]
        # @return [Record]
        def resolve_generics definitions, context_type
          Record.new(fields.transform_values { |type| type.resolve_generics(definitions, context_type) },
                     optional_keys, written_as_hash: written_as_hash?)
        end

        # A record is a value type with no name of its own to resolve
        #
        # @return [Boolean]
        def rooted?
          true
        end

        # @return [Boolean]
        def defined?
          true
        end

        # @return [Boolean]
        def generic?
          any_generic?
        end

        # @return [self]
        def without_nil
          self
        end

        # @return [self]
        def order_nil_last
          self
        end

        # @return [self]
        def downcast_to_literal_if_possible
          self
        end

        # A record is the erased form of nothing; its erased form is a Hash.
        #
        # @param _other [ComplexType::UniqueType, Record]
        # @return [Boolean]
        def erased_version_of? _other
          false
        end

        # @return [ComplexType]
        def reduce_class_type
          ComplexType.new([self])
        end

        # @return [ComplexType]
        def reduce_object
          ComplexType.new([self])
        end

        # A record has no alias name, so only its fields qualify.
        #
        # @param api_map [ApiMap]
        # @param gates [Array<String>]
        # @return [Record]
        def unalias_and_qualify api_map, *gates
          qualify(api_map, *gates)
        end

        # @param named_types [Hash{String => ComplexType}]
        # @return [Record]
        def expand named_types
          Record.new(fields.transform_values { |type| type.expand(named_types) }, optional_keys,
                     written_as_hash: written_as_hash?)
        end

        # @param dst [ComplexType, ComplexType::UniqueType]
        # @return [Record]
        def self_to_type dst
          Record.new(fields.transform_values { |type| type.self_to_type(dst) }, optional_keys,
                     written_as_hash: written_as_hash?)
        end

        # A record has no name to replace, so +new_name+ is ignored and
        # the block sees only the named types in its fields.
        #
        # @param _new_name [String, nil]
        # @yieldparam t [UniqueType]
        # @yieldreturn [UniqueType]
        # @return [Record]
        def transform _new_name = nil, &transform_type
          Record.new(fields.transform_values { |type| type.transform(&transform_type) }, optional_keys,
                     written_as_hash: written_as_hash?)
        end

        # @yieldparam named_type [UniqueType]
        # @yieldreturn [UniqueType, nil]
        # @return [Record, nil]
        def qualify_parts &block
          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          parts = fields.transform_values { |type| type.qualify_parts(&block) }
          return nil if parts.value?(nil)

          Record.new(parts, optional_keys, written_as_hash: written_as_hash?)
        end

        # @param other [ComplexType, ComplexType::UniqueType, Record]
        # @yieldparam mine [Record]
        # @yieldparam theirs [ComplexType, ComplexType::UniqueType, Record]
        # @yieldreturn [ComplexType, ComplexType::UniqueType, Record]
        # @return [ComplexType, ComplexType::UniqueType, Record]
        def combine_via other
          yield self, other
        end

        # Typedef has no record form, so a record converts as its Hash.
        #
        # @return [Object]
        # @sg-ignore https://github.com/castwide/solargraph/pull/1244
        def to_typedef_typeset
          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          hash_type.to_typedef_typeset
        end

        # ComplexType forwards TypeMethods to its first member, so a record
        # answers them as the Hash it describes, e.g. +name+ is 'Hash'.
        #
        # @param name [Symbol]
        # @return [Object]
        # @sg-ignore https://github.com/castwide/solargraph/pull/1244
        def method_missing(name, ...)
          return hash_type.public_send(name, ...) if TypeMethods.public_method_defined?(name)

          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          super
        end

        # @param name [Symbol]
        # @param include_private [Boolean]
        # @return [Boolean]
        # @sg-ignore https://github.com/castwide/solargraph/pull/1244
        def respond_to_missing? name, include_private = false
          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          TypeMethods.public_method_defined?(name) || super
        end

        # @param situation [:method_call, :return_type, :assignment]
        # @return [:invariant, :covariant, :contravariant]
        def erased_variance situation = :method_call
          hash_type.erased_variance(situation)
        end

        # @param api_map [ApiMap]
        # @param expected [ComplexType, ComplexType::UniqueType, Record]
        # @param situation [:method_call, :assignment, :return_type]
        # @param rules [Array<Symbol>]
        # @param variance [:invariant, :covariant, :contravariant]
        # @return [Boolean]
        # @sg-ignore https://github.com/castwide/solargraph/pull/1244
        def conforms_to? api_map, expected, situation, rules = [],
                         variance: erased_variance(situation)
          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          expected.satisfied_by?(self, api_map, situation, rules, variance: variance)
        end

        # A record conforms to a Hash type that accepts each of its keys,
        # by class or by literal, and each of its values.
        #
        # @param expected [ComplexType::UniqueType]
        # @param api_map [ApiMap]
        # @param situation [:method_call, :assignment, :return_type]
        # @param rules [Array<Symbol>]
        # @param variance [:invariant, :covariant, :contravariant]
        # @return [Boolean]
        # @sg-ignore https://github.com/castwide/solargraph/pull/1244
        def conforms_to_unique? expected, api_map, situation, rules = [],
                                variance: erased_variance(situation)
          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          hash_type.conforms_to_unique?(expected, api_map, situation, rules, variance: variance) ||
            # @sg-ignore https://github.com/castwide/solargraph/pull/1244
            literal_hash_type.conforms_to_unique?(expected, api_map, situation, rules, variance: variance)
        end

        # Another record satisfies this one field by field: it has every
        # required field, no unlisted one, and each field it has conforms.
        # A record written as a Hash type is a Hash type: no Hash type
        # satisfies an RBS record, and a Hash satisfies one by Hash rules.
        #
        # @param inferred [ComplexType, ComplexType::UniqueType, Record]
        # @param api_map [ApiMap]
        # @param situation [:method_call, :assignment, :return_type]
        # @param rules [Array<Symbol>]
        # @param variance [:invariant, :covariant, :contravariant]
        # @return [Boolean]
        def satisfied_by? inferred, api_map, situation, rules = [],
                          variance: inferred.erased_variance(situation)
          return satisfied_by_hash?(inferred, api_map, situation, rules, variance) unless inferred.is_a?(Record)
          return false if inferred.written_as_hash? && !written_as_hash?
          return false unless (inferred.fields.keys - fields.keys).empty?

          fields.all? do |key, type|
            theirs = inferred.fields[key]
            next optional?(key) if theirs.nil?
            next false if inferred.optional?(key) && !optional?(key)

            theirs.conforms_to?(api_map, type, situation, rules, variance: variance)
          end
        end

        # `[]`, `fetch`, `[]=` and `delete` get overloads keyed by each
        # field's literal key; every other method is the Hash's own.
        #
        # @param api_map [ApiMap]
        # @param method_name [String]
        # @return [::Array<Pin::Method>]
        def reachable_method_stack api_map, method_name
          return [field_reader] if method_name == '[]'
          return [field_fetcher] if method_name == 'fetch'
          return [field_writer] if method_name == '[]='
          return [field_deleter] if method_name == 'delete'

          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          hash_type.reachable_method_stack(api_map, method_name)
        end

        # Yields this record and its definition of +word+, as a UniqueType
        # does, so a call on a record reaches its per-field overloads.
        #
        # @param word [String]
        # @param api_map [ApiMap]
        # @yieldparam receiver [Record]
        # @yieldparam pins [::Array<Pin::Method>]
        # @yieldreturn [ComplexType]
        # @return [ComplexType]
        def call_type word, api_map
          pins = reachable_method_stack(api_map, word).first(1)
          return ComplexType::UNDEFINED if pins.empty?

          yield self, pins
        end

        # @param api_map [ApiMap]
        # @return [Array<Pin::Method>]
        # @sg-ignore https://github.com/castwide/solargraph/pull/1244
        def reachable_methods api_map
          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          hash_type.reachable_methods(api_map)
        end

        # @param api_map [ApiMap]
        # @param quack [String]
        # @return [Boolean]
        # @sg-ignore https://github.com/castwide/solargraph/pull/1244
        def provides_duck_method? api_map, quack
          # @sg-ignore https://github.com/castwide/solargraph/pull/1244
          hash_type.provides_duck_method?(api_map, quack)
        end

        protected

        def equality_fields
          [fields.to_a, optional_keys.sort_by(&:to_s), written_as_hash?]
        end

        private

        # @param inferred [ComplexType, ComplexType::UniqueType]
        # @param api_map [ApiMap]
        # @param situation [:method_call, :assignment, :return_type]
        # @param rules [Array<Symbol>]
        # @param variance [:invariant, :covariant, :contravariant]
        # @return [Boolean]
        def satisfied_by_hash? inferred, api_map, situation, rules, variance
          if written_as_hash?
            return inferred.conforms_to?(api_map, ComplexType.new([literal_hash_type]), situation, rules,
                                         variance: variance)
          end
          # Only a Record satisfies an RBS record; an inferred duck type passes, as with any UniqueType
          inferred.duck_type?
        end

        # `Hash#[]` with an overload per field, `(:name) -> String` for a
        # required field and `(:port) -> Integer?` for an optional one,
        # then `(key) -> nil` for a key the record doesn't list.
        #
        # @return [Pin::Method]
        def field_reader
          method = Pin::Method.new(name: '[]', closure: Pin::Namespace.new(name: 'Hash', source: :record),
                                   signatures: [], source: :record)
          fields.each do |key, type|
            return_type = optional?(key) ? ComplexType.new([type, ComplexType::NIL]) : type
            method.signatures << signature(method, return_type, [ComplexType.parse(key_literal(key))])
          end
          method.signatures << signature(method, ComplexType::NIL, [ComplexType::UNDEFINED])
          method
        end

        # `Hash#fetch` with overloads per field, `(:port) -> Integer` and
        # `[T] (:port, T) -> (Integer | T)`, then `(key) -> bot` and
        # `[T] (key, T) -> T` for a key the record doesn't list.
        #
        # @return [Pin::Method]
        def field_fetcher
          method = Pin::Method.new(name: 'fetch', closure: Pin::Namespace.new(name: 'Hash', source: :record),
                                   signatures: [], source: :record)
          default = ComplexType.parse('generic<T>')
          fields.each do |key, type|
            literal = ComplexType.parse(key_literal(key))
            with_default = optional?(key) ? ComplexType.new([type, default]) : type
            method.signatures << signature(method, type, [literal])
            method.signatures << signature(method, with_default, [literal, default], generics: ['T'])
          end
          method.signatures << signature(method, ComplexType::BOT, [ComplexType::UNDEFINED])
          method.signatures << signature(method, default, [ComplexType::UNDEFINED, default], generics: ['T'])
          method
        end

        # `Hash#[]=` with an overload per field, `(:port, Integer) ->
        # Integer`, nil-less for an optional one, and none for an unlisted
        # key, so other values and keys are wrong arguments.
        #
        # @return [Pin::Method]
        def field_writer
          method = Pin::Method.new(name: '[]=', closure: Pin::Namespace.new(name: 'Hash', source: :record),
                                   scope: :instance, signatures: [], source: :record)
          fields.each do |key, type|
            method.signatures << signature(method, type, [ComplexType.parse(key_literal(key)), type],
                                           names: %w[key value])
          end
          method
        end

        # `Hash#delete` with an overload per optional field, `(:port) ->
        # Integer?`, so deleting a required key is a wrong argument. With
        # no optional field, its one overload takes no key at all.
        #
        # @return [Pin::Method]
        def field_deleter
          method = Pin::Method.new(name: 'delete', closure: Pin::Namespace.new(name: 'Hash', source: :record),
                                   scope: :instance, signatures: [], source: :record)
          fields.each do |key, type|
            next unless optional?(key)

            literal = ComplexType.parse(key_literal(key))
            method.signatures << signature(method, ComplexType.new([type, ComplexType::NIL]), [literal])
          end
          # TypeChecker#arity_problems_for needs at least one overload
          method.signatures << signature(method, ComplexType::BOT, [ComplexType::BOT]) if method.signatures.empty?
          method
        end

        # @param method [Pin::Method]
        # @param return_type [ComplexType]
        # @param parameter_types [Array<ComplexType>]
        # @param generics [Array<String>]
        # @param names [Array<String>] the parameters' names, in order
        # @return [Pin::Signature]
        def signature method, return_type, parameter_types, generics: [], names: %w[key default]
          signature = Pin::Signature.new(generics: generics, parameters: [], closure: method,
                                         return_type: return_type, source: :record)
          parameter_types.zip(names) do |type, name|
            signature.parameters << Pin::Parameter.new(name: name, closure: signature, source: :record, return_type: type)
          end
          signature
        end

        # @param key [::Symbol, ::String]
        # @return [String] the key as an RBS literal, e.g. `:name` or `'id'`
        def key_literal key
          key.is_a?(::String) ? "'#{key}'" : key.inspect
        end

        # @param key [::Symbol, ::String]
        # @return [String] `name:` for a plain symbol key, else e.g. `'id' =>`
        def key_label key
          return "#{key}:" if key.is_a?(::Symbol) && key.inspect == ":#{key}"

          "#{key_literal(key)} =>"
        end
      end
    end
  end
end
