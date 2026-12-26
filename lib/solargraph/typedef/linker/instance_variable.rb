# frozen_string_literal: true

module Solargraph
  module Typedef
    module Linker
      class InstanceVariable < Base
        # @return [Array<Pin::Base>]
        def resolve
          receiver.context.reachable_instance_variables(api_map, link.word)
        end
      end
    end
  end
end
