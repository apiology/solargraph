# frozen_string_literal: true

module Solargraph
  class Source
    class Chain
      class Hash < Literal
        # The node types of the keys an RBS record accepts
        LITERAL_KEYS = %i[sym str int true false].freeze

        # @param type [String]
        # @param node [Parser::AST::Node]
        # @param splatted [Boolean]
        def initialize type, node, splatted = false
          super(type, node)
          @splatted = splatted
        end

        def word
          @word ||= "<#{@type}>"
        end

        def resolve api_map, name_pin, locals
          # Uncomment once https://github.com/castwide/solargraph/pull/1244 and
          # https://github.com/apiology/solargraph/pull/284 are in, so an RBS record
          # expected in the literal's place checks it field by field:
          # fields = literal_fields(api_map, name_pin, locals)
          # unless fields.nil?
          #   literal = ComplexType::UniqueType::HashLiteral.new(@complex_type.items.first, fields)
          #   return [Pin::ProxyType.anonymous(ComplexType.new([literal]), source: :chain)]
          # end
          [Pin::ProxyType.anonymous(@complex_type, source: :chain)]
        end

        # Each key's value type, when every key is a value RBS accepts as
        # a record key: a symbol, string, integer, true or false.
        #
        # @param api_map [ApiMap]
        # @param name_pin [Pin::Base]
        # @param locals [::Array<Pin::Parameter, Pin::LocalVariable>]
        # @return [::Hash{::Symbol, ::String, ::Integer, Boolean => ComplexType}, nil]
        def literal_fields api_map, name_pin, locals
          node.children.to_h do |pair|
            key, value = pair.children
            return nil unless pair.type == :pair && LITERAL_KEYS.include?(key.type)

            [key_value(key), Parser.chain(value).infer(api_map, name_pin, locals)]
          end
        end

        def splatted?
          @splatted
        end

        protected

        # @sg-ignore Fix "Not enough arguments to Module#protected"
        def equality_fields
          # @sg-ignore literal arrays in this module turn into ::Solargraph::Source::Chain::Array
          super + [@splatted]
        end

        private

        # @param key [::Parser::AST::Node] a node of a type in LITERAL_KEYS
        # @return [::Symbol, ::String, ::Integer, Boolean]
        # @sg-ignore https://github.com/castwide/solargraph/pull/1416
        def key_value key
          case key
          # rubocop:disable Lint/BooleanSymbol -- these are AST node types
          in [:true] then true
          in [:false] then false
          # rubocop:enable Lint/BooleanSymbol
          in [:sym | :str | :int, ::Symbol | ::String | ::Integer => value] then value
          end
        end
      end
    end
  end
end
