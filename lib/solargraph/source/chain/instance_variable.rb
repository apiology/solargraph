# frozen_string_literal: true

module Solargraph
  class Source
    class Chain
      class InstanceVariable < Link
        # @param word [String]
        # @param node [Parser::AST::Node, nil] The node representing the variable
        # @param location [Location, nil] The location of the variable reference in the source
        def initialize word, node, location
          super(word)
          @node = node
          @location = location
        end

        def resolve api_map, name_pin, locals
          ivars = name_pin.context.reachable_instance_variables(api_map, word)
          out = api_map.var_at_location(ivars, word, name_pin, location)
          [out].compact
        end

        private

        # @return [Location, nil]
        attr_reader :location
      end
    end
  end
end
