# frozen_string_literal: true

module Solargraph
  class Source
    class Chain
      class Variable < Link
        def resolve api_map, name_pin, locals
          name_pin.context.reachable_instance_variables(api_map, word)
        end
      end
    end
  end
end
