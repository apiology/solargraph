# frozen_string_literal: true

module Solargraph
  module Pin
    class Block < Callable
      include Breakable

      # @return [Parser::AST::Node]
      attr_reader :receiver

      # @return [Parser::AST::Node]
      attr_reader :node

      # @param receiver [Parser::AST::Node, nil]
      # @param node [Parser::AST::Node, nil]
      # @param context [Type, nil]
      # @param args [::Array<Parameter>]
      # @param class_eval_namespace [String, nil] The class or module a
      #   class_eval block opens, as written
      # @param [Hash{Symbol => Object}] splat
      def initialize receiver: nil, args: [], context: nil, node: nil, class_eval_namespace: nil, **splat
        super(**splat, parameters: args)
        @class_eval_namespace = class_eval_namespace
        @receiver = receiver
        @context = context
        @return_type = ComplexType.parse('::Proc')
        @node = node
        @name = '<block>'
      end

      # @param api_map [ApiMap]
      # @return [void]
      def rebind api_map
        @rebind ||= maybe_rebind(api_map)
      end

      def binder
        out = @rebind if @rebind&.defined?
        out ||= super
      end

      # @return [String]
      def self_namespace
        @class_eval_namespace || super
      end

      def context
        @context = @rebind if @rebind&.defined?
        super
      end

      # @param api_map [ApiMap]
      # @param yield_types [::Array<Type>]
      # @param parameters [::Array<Parameter>]
      #
      # @return [::Array<Type>]
      # @sg-ignore https://github.com/castwide/solargraph/pull/1415
      def destructure_yield_types api_map, yield_types, parameters
        # a block with several parameters destructures a single yielded value
        if yield_types.length == 1 && parameters.length > 1
          # @sg-ignore https://github.com/castwide/solargraph/pull/1415
          return parameters.each_index.map { |idx| yield_types.fetch(0).destructured_type(api_map, idx) }
        end
        parameters.map.with_index { |_, idx| yield_types[idx] || ComplexType::UNDEFINED }
      end

      # @param api_map [ApiMap]
      # @return [::Array<Type>]
      def typify_parameters api_map
        chain = Parser.chain(receiver, filename, node)
        # @sg-ignore Need to add nil check here
        clip = api_map.clip_at(location.filename, location.range.start)
        locals = clip.locals - [self]
        # @sg-ignore Need to add nil check here
        meths = chain.define(api_map, closure, locals)
        # @todo Convert logic to use signatures
        # @param meth [Pin::Method]
        meths.each do |meth|
          next if meth.block.nil?

          # @sg-ignore flow sensitive typing needs to handle attrs
          yield_types = meth.block.parameters.map(&:return_type)
          # 'arguments' is what the method says it will yield to the
          # block; 'parameters' is what the block accepts
          argument_types = destructure_yield_types(api_map, yield_types, parameters)
          param_types = argument_types.each_with_index.map do |arg_type, idx|
            param = parameters.fetch(idx)
            # @sg-ignore https://github.com/castwide/solargraph/pull/1415
            #   https://github.com/castwide/solargraph/pull/1461
            param_type = chain.base.infer(api_map, param, locals)
            unless arg_type.nil?
              # @sg-ignore https://github.com/castwide/solargraph/pull/1461
              if arg_type.any_generic? && param_type.defined?
                # @sg-ignore Need to add nil check here
                namespace_pin = api_map.get_namespace_pins(meth.namespace, closure.namespace).first
                # @sg-ignore https://github.com/castwide/solargraph/pull/1461
                arg_type.resolve_generics(namespace_pin, param_type)
              else
                # @sg-ignore https://github.com/castwide/solargraph/pull/1461
                arg_type.self_to_type(chain.base.infer(api_map, self, locals)).qualify(api_map, *meth.gates)
              end
            end
          end
          return param_types if param_types.all?(&:defined?)
        end
        parameters.map { ComplexType::UNDEFINED }
      end

      private

      # @param api_map [ApiMap]
      # @return [Type]
      def maybe_rebind api_map
        return ComplexType::UNDEFINED unless receiver

        # @sg-ignore Need to add nil check here
        chain = Parser.chain(receiver, location.filename, node)
        # @sg-ignore Need to add nil check here
        locals = api_map.source_map(location.filename).locals_at(location)
        # @sg-ignore Need to add nil check here
        receiver_pin = chain.define(api_map, closure, locals).first
        return ComplexType::UNDEFINED unless receiver_pin

        types = receiver_pin.docstring.tag(:yieldreceiver)&.types
        return ComplexType::UNDEFINED unless types&.any?

        name_pin = self
        # if we have Foo.bar { |x| ... }, and the bar method references self...
        target = if chain.base.defined?
                   # figure out Foo
                   chain.base.infer(api_map, name_pin, locals)
                 else
                   # if not, any self there must be the context of our closure
                   # @sg-ignore Need to add nil check here
                   closure.full_context
                 end

        ComplexType.try_parse(*types).qualify(api_map, *receiver_pin.gates).self_to_type(target)
      end
    end
  end
end
