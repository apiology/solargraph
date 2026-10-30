# frozen_string_literal: true

module Solargraph
  module Pin
    module Common
      # @!method source
      #   @abstract
      #   @return [Source, nil]
      # @!method reset_generated!
      #   @abstract
      #   @return [void]
      # @type @closure [Pin::Closure, nil]
      # @type @binder [ComplexType, ComplexType::UniqueType, nil]

      # @todo Missed nil violation
      # @return [Location, nil]
      attr_accessor :location

      # @param value [Pin::Closure]
      # @return [void]
      def closure= value
        @closure = value
        # remove cached values generated from closure
        reset_generated!
      end

      # @return [Pin::Closure, nil]
      def closure
        unless @closure
          Solargraph.assert_or_log(:closure,
                                   "Closure not set on #{self.class} #{name.inspect} from #{source.inspect}")
        end
        @closure
      end

      # @return [String]
      def name
        @name ||= ''
      end

      # @todo redundant with Base#return_type?
      # @return [ComplexType]
      def return_type
        @return_type ||= ComplexType::UNDEFINED
      end

      # @return [ComplexType, ComplexType::UniqueType]
      def context
        # Get the static context from the nearest namespace
        @context ||= find_context
      end

      # Dispatches to the receiver's own #context; an alias would bind
      # to this one and skip Closure#context's instance reduction.
      #
      # @return [ComplexType, ComplexType::UniqueType]
      def full_context
        context
      end

      # The namespace this pin is lexically defined in: the nearest
      # enclosing class or module, or the namespace of the nearest
      # enclosing method. Blocks are passed through, as Ruby does for
      # constant definitions.
      #
      # @return [String]
      def namespace
        here = closure
        return '' if here.nil?
        return here.path if here.is_a?(Pin::Namespace)

        here.namespace
      end

      # The namespace self is an instance or the singleton of in this
      # pin's code, as written; a block rebound from a type at runtime
      # is not followed.
      #
      # @return [String]
      def self_namespace
        here = closure
        here ? here.self_namespace : ''
      end

      # Whether self in this pin's code is a class object or an
      # instance, as written.
      #
      # @return [::Symbol] :class or :instance
      def self_scope
        here = closure
        here ? here.self_scope : :class
      end

      # @return [ComplexType, ComplexType::UniqueType]
      # @sg-ignore https://github.com/castwide/solargraph/pull/1100
      def binder
        @binder || context
      end

      # @return [String]
      def comments
        @comments ||= ''
      end

      # @return [String]
      def path
        @path ||= name.empty? ? context.namespace : "#{context.namespace}::#{name}"
      end

      # @yieldparam [Pin::Base]
      # @return [void, Enumerator<Pin::Base>]
      def each_closure &block
        return enum_for(:each_closure) unless block_given?

        here = closure
        until here.nil?
          yield here
          here = here&.closure
        end
      end

      protected

      attr_writer :context

      private

      # @return [ComplexType]
      def find_context
        here = closure
        until here.nil?
          if here.is_a?(Pin::Namespace)
            return here.return_type
          elsif here.is_a?(Pin::Method)
            return here.context
          end
          # @sg-ignore Need to add nil check here
          here = here.closure
        end
        ComplexType::ROOT
      end
    end
  end
end
