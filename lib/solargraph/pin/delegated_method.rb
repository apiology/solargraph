# frozen_string_literal: true

module Solargraph
  module Pin
    # A DelegatedMethod is a more complicated version of a MethodAlias that
    # allows aliasing a method from a different closure (class/module etc).
    class DelegatedMethod < Pin::Method
      # @return [Boolean]
      def body?
        false
      end

      # A DelegatedMethod can be constructed with either a :resolved_method
      # pin, or a :receiver_chain. When a :receiver_chain is supplied, it
      # will be used to *dynamically* resolve a receiver type within the
      # given closure/scope, and the delegated method will then be resolved
      # to a method pin on that type.
      #
      # @param method [Method, nil] an already resolved method pin.
      # @param receiver [Source::Chain, nil] the source code used to resolve the receiver for this delegated method.
      # @param name [String, nil]
      # @param receiver_method_name [String, nil] the method name that will be called on the receiver (defaults to :name).
      # @param [Hash{Symbol => Object}] splat
      def initialize(method: nil, receiver: nil, name: method&.name, receiver_method_name: name, **splat)
        raise ArgumentError, 'either :method or :receiver is required' if (method && receiver) || (!method && !receiver)
        # @sg-ignore Need to add nil check here
        super(name: name, **splat)

        @receiver_chain = receiver
        @resolved_method = method
        @receiver_method_name = receiver_method_name
      end

      def inner_desc
        "#{name} => #{@receiver_chain}##{@receiver_method_name}"
      end

      def location
        return super if super

        @resolved_method&.send(:location)
      end

      def type_location
        return super if super

        @resolved_method&.send(:type_location)
      end

      # A union receiver shows the definition on its first type.
      %i[comments parameters].each do |method|
        define_method(method) do
          # @sg-ignore Need to set context correctly in define_method blocks
          @resolved_method ? @resolved_method.send(method) : super()
        end
      end

      # A union receiver returns what the definition on any of its types
      # returns.
      #
      # @return [ComplexType]
      # @sg-ignore https://github.com/castwide/solargraph/pull/1364
      def return_type
        union = @union_return_type
        return union if union

        resolved = @resolved_method
        resolved ? resolved.return_type : super
      end

      # A union receiver takes the arguments of the definition on any of its
      # types.
      #
      # @return [::Array<Signature>]
      def signatures
        definitions = @resolved_methods
        return definitions.flat_map(&:signatures) if definitions && definitions.length > 1

        resolved = @resolved_method
        resolved ? resolved.signatures : super
      end

      # A union receiver has no one definition to stand for this pin, so it
      # realizes as itself.
      #
      # @param api_map [ApiMap]
      def realize api_map
        resolve_method(api_map)
        resolved = @resolved_method
        return super if resolved.nil? || @union_return_type

        resolved.realize(api_map)
      end

      # @param api_map [ApiMap]
      def infer api_map
        resolve_method(api_map)
        resolved = @resolved_method
        return super if resolved.nil? || @union_return_type

        resolved.infer(api_map)
      end

      # @param api_map [ApiMap]
      def typify api_map
        delegated_type(api_map, probe_undeclared: false) || super
      end

      # @param api_map [ApiMap]
      def probe api_map
        delegated_type(api_map, probe_undeclared: true) || super
      end

      # @param api_map [ApiMap]
      def resolvable? api_map
        resolve_method(api_map)
        !!@resolved_method
      end

      private

      # Resolves the receiver chain and method name to a method pin, resetting any previously resolution.
      #
      # @param api_map [ApiMap]
      # @return [Pin::Method, nil]
      # @sg-ignore Declared return type ::Solargraph::Pin::Method, nil
      #   does not match inferred type nil, false for
      #   Solargraph::Pin::DelegatedMethod#resolve_method
      def resolve_method api_map
        return if @resolved_method

        # @sg-ignore Need to add nil check here
        resolver = @receiver_chain.define(api_map, self, []).first

        unless resolver
          # @sg-ignore Need to add nil check here
          Solargraph.logger.warn "Delegated receiver for #{path} was resolved to nil from `#{print_chain(@receiver_chain)}'"
          return
        end

        # @sg-ignore Need to add nil check here
        receiver_type = resolver.return_type

        # @sg-ignore Need to add nil check here
        return if receiver_type.undefined?

        @receiver_type = receiver_type
        definitions = []
        # each type in a union yields the definition a call on it runs
        # @sg-ignore https://github.com/apiology/solargraph/pull/280
        #   https://github.com/apiology/solargraph/pull/573
        return_type = receiver_type.call_return_type(@receiver_method_name, api_map) do |_receiver, method_pin|
          definitions.push method_pin
          method_pin.return_type
        end
        @resolved_methods = definitions
        # a union receiver yields one definition per type in it
        @union_return_type = return_type if definitions.length > 1
        @resolved_method = definitions.first
      end

      # What a call to the delegated method returns, or nil when it does not
      # resolve; a union receiver calls the definition on each type in the
      # union.
      #
      # @param api_map [ApiMap]
      # @param probe_undeclared [Boolean] probe definitions that declare no type
      # @return [ComplexType, ComplexType::UniqueType, nil]
      def delegated_type api_map, probe_undeclared:
        resolve_method(api_map)
        resolved = @resolved_method
        return unless resolved

        receiver_type = @receiver_type
        name = @receiver_method_name
        return definition_type(resolved, api_map, probe_undeclared: probe_undeclared) unless receiver_type && name

        # @sg-ignore https://github.com/apiology/solargraph/pull/280
        #   https://github.com/apiology/solargraph/pull/573
        receiver_type.call_return_type(name, api_map) do |_receiver, method_pin|
          definition_type(method_pin, api_map, probe_undeclared: probe_undeclared)
        end
      end

      # @param method_pin [Pin::Method]
      # @param api_map [ApiMap]
      # @param probe_undeclared [Boolean]
      # @return [ComplexType, ComplexType::UniqueType]
      def definition_type method_pin, api_map, probe_undeclared:
        type = method_pin.typify(api_map)
        probe_undeclared && type.undefined? ? method_pin.probe(api_map) : type
      end

      # helper to print a source chain as code, probably not 100% correct.
      #
      # @param chain [Source::Chain]
      # @return [String]
      def print_chain chain
        out = +''
        chain.links.each_with_index do |link, index|
          if index.positive?
            if Source::Chain::Constant
              out << '::' unless link.word.start_with?('::')
            else
              out << '.'
            end
          end
          out << link.word
        end
        out
      end
    end
  end
end
