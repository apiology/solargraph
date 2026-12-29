# frozen_string_literal: true

module Solargraph
  # Convert RBS types to complex types and pins.
  #
  module RbsTranslator
    RBS_TO_YARD_TYPE = {
      'bool' => 'Boolean',
      'string' => 'String',
      'int' => 'Integer',
      'untyped' => '',
      'NilClass' => 'nil'
    }.freeze

    # Relative type names (e.g. `Bar` in an inline `#: () -> Bar`) stay
    # unrooted so they resolve against the pin's namespace like YARD tags
    # do. Absolute names (`::Bar`, or any name from an RBS environment
    # after `resolve_type_names`) and RBS builtins stay rooted.
    #
    # rubocop:disable Layout/LineLength
    # @param type [RBS::Types::Bases::Bool, RBS::Types::Bases::Void, RBS::Types::Bases::Any, RBS::Types::Bases::Nil, RBS::Types::Bases::Top, RBS::Types::Bases::Bottom, RBS::Types::Bases::Self, RBS::Types::Bases::Instance, RBS::Types::Bases::Class, RBS::Types::Variable, RBS::Types::ClassSingleton, RBS::Types::Interface, RBS::Types::ClassInstance, RBS::Types::Alias, RBS::Types::Tuple, RBS::Types::Record, RBS::Types::Optional, RBS::Types::Union, RBS::Types::Intersection, RBS::Types::Proc, RBS::Types::Literal]
    # rubocop:enable Layout/LineLength
    # @param type_alias_decls [Hash{String => RBS::AST::Declarations::TypeAlias}]
    # @return [ComplexType]
    def self.to_complex_type type, type_alias_decls: {}
      ComplexType.try_parse(type_to_tag(type, type_alias_decls))
    end

    # @param param_type [RBS::Types::Function::Param]
    # @param name [String]
    # @param decl [Symbol]
    # @param closure [Pin::Callable]
    # @param type_alias_decls [Hash{String => RBS::AST::Declarations::TypeAlias}]
    # @return [Pin::Parameter]
    def self.to_parameter_pin param_type, name, decl, closure, type_alias_decls: {}
      return_type = if decl == :restarg
                      ComplexType.parse('Array')
                    elsif decl == :kwrestarg
                      ComplexType.parse('Hash{Symbol => Object}')
                    else
                      RbsTranslator.to_complex_type(param_type.type, type_alias_decls: type_alias_decls)
                    end
      Solargraph::Pin::Parameter.new(decl: decl, name: name, closure: closure, return_type: return_type, source: :rbs, type_location: to_sg_location(param_type.location) || closure.type_location)
    end

    # @param method_type [RBS::MethodType, RBS::Types::Block]
    # @param closure [Pin::Callable]
    # @param parameter_names [Array<String>]
    # @param type_alias_decls [Hash{String => RBS::AST::Declarations::TypeAlias}]
    # @return [Array<Pin::Parameter>]
    def self.to_parameter_pins method_type, closure, parameter_names = [], type_alias_decls: {}
      if defined?(RBS::Types::UntypedFunction) && method_type.type.is_a?(RBS::Types::UntypedFunction)
        return [
          Solargraph::Pin::Parameter.new(decl: :restarg, name: 'arg', closure: closure, source: :rbs)
        ]
      end

      arg_num = 0
      params = []
      method_type.type.required_positionals.each do |param|
        # @sg-ignore https://github.com/castwide/solargraph/pull/1258
        params.push RbsTranslator.to_parameter_pin(param, param.name&.to_s || parameter_names[arg_num] || "arg_#{arg_num}", :arg, closure, type_alias_decls: type_alias_decls)
        arg_num += 1
      end
      method_type.type.optional_positionals.each do |param|
        # @sg-ignore https://github.com/castwide/solargraph/pull/1258
        params.push RbsTranslator.to_parameter_pin(param, param.name&.to_s || parameter_names[arg_num] || "arg_#{arg_num}", :optarg, closure, type_alias_decls: type_alias_decls)
        arg_num += 1
      end
      if method_type.type.rest_positionals
        rest_positionals = method_type.type.rest_positionals
        # @sg-ignore Need defined? support
        rest_name = rest_positionals.name&.to_s || parameter_names[arg_num] || "arg_#{arg_num}"
        params.push RbsTranslator.to_parameter_pin(rest_positionals, rest_name, :restarg, closure, type_alias_decls: type_alias_decls)
        arg_num += 1
      end
      method_type.type.required_keywords.each do |param|
        # @sg-ignore Need better generic inference here
        params.push RbsTranslator.to_parameter_pin(param.last, param.first.to_s, :kwarg, closure, type_alias_decls: type_alias_decls)
        arg_num += 1
      end
      method_type.type.optional_keywords.each do |param|
        # @sg-ignore Need better generic inference here
        params.push RbsTranslator.to_parameter_pin(param.last, param.first.to_s, :kwoptarg, closure, type_alias_decls: type_alias_decls)
        arg_num += 1
      end
      if method_type.type.rest_keywords
        rest_keywords = method_type.type.rest_keywords
        # @sg-ignore Need defined? support
        rest_keywords_name = rest_keywords.name&.to_s || parameter_names[arg_num] || "arg_#{arg_num}"
        params.push RbsTranslator.to_parameter_pin(rest_keywords, rest_keywords_name, :kwrestarg, closure, type_alias_decls: type_alias_decls)
      end
      params
    end

    # @param method_type [RBS::MethodType]
    # @param closure [Pin::Callable]
    # @param parameter_names [Array<String>]
    # @param type_alias_decls [Hash{String => RBS::AST::Declarations::TypeAlias}]
    # @return [Pin::Signature]
    def self.to_signature method_type, closure, parameter_names = [], type_alias_decls: {}
      # There may be edge cases here around different signatures
      # having different type params / orders - we may need to match
      # this data model and have generics live in signatures to
      # handle those correctly
      generics = method_type.type_params.map(&:name).map(&:to_s).uniq
      parameters = to_parameter_pins(method_type, closure, parameter_names, type_alias_decls: type_alias_decls)
      return_type = to_complex_type(method_type.type.return_type, type_alias_decls: type_alias_decls)
      block = if method_type.block
        # @sg-ignore https://github.com/castwide/solargraph/pull/1258
        block_parameters = to_parameter_pins(method_type.block, closure, type_alias_decls: type_alias_decls)
        block_return_type = to_complex_type(method_type.block.type.return_type, type_alias_decls: type_alias_decls)
        Pin::Signature.new(generics: generics, parameters: block_parameters, return_type: block_return_type, source: :rbs, type_location: closure.location, closure: closure)
      end
      Pin::Signature.new(generics: generics, parameters: parameters, return_type: return_type, block: block,
                         block_required: method_type.block&.required || false, source: :rbs, type_location: closure.location, closure: closure)
    end

    # @param location [RBS::Location, nil]
    # @return [Solargraph::Location, nil]
    def self.to_sg_location location
      return nil if location.nil? || location.name.nil?

      start_pos = Position.new(location.start_line - 1, location.start_column)
      end_pos = Position.new(location.end_line - 1, location.end_column)
      range = Range.new(start_pos, end_pos)
      Location.new(location.name.to_s, range)
    end

    class << self
      private

      # rubocop:disable Layout/LineLength
      # @param type [RBS::Types::Bases::Bool, RBS::Types::Bases::Void, RBS::Types::Bases::Any, RBS::Types::Bases::Nil, RBS::Types::Bases::Top, RBS::Types::Bases::Bottom, RBS::Types::Bases::Self, RBS::Types::Bases::Instance, RBS::Types::Bases::Class, RBS::Types::Variable, RBS::Types::ClassSingleton, RBS::Types::Interface, RBS::Types::ClassInstance, RBS::Types::Alias, RBS::Types::Tuple, RBS::Types::Record, RBS::Types::Optional, RBS::Types::Union, RBS::Types::Intersection, RBS::Types::Proc, RBS::Types::Literal]
      # rubocop:enable Layout/LineLength
      # @param type_alias_decls [Hash{String => RBS::AST::Declarations::TypeAlias}]
      # @param expanding_aliases [Array<String>] Names of aliases already
      #   being expanded in this call chain, to detect recursive aliases
      # @return [String]
      def type_to_tag type, type_alias_decls = {}, expanding_aliases = []
        case type
        when RBS::Types::Optional
          "#{type_to_tag(type.type, type_alias_decls, expanding_aliases)}, nil"
        when RBS::Types::Bases::Bool
          '::Boolean'
        when RBS::Types::Tuple
          "::Array(#{type.types.map { |t| type_to_tag(t, type_alias_decls, expanding_aliases) }.join(', ')})"
        when RBS::Types::Literal
          type.literal.inspect
        when RBS::Types::Union
          type.types.map { |t| type_to_tag(t, type_alias_decls, expanding_aliases) }.join(', ')
        when RBS::Types::Record
          # Uncomment once https://github.com/castwide/solargraph/pull/1104 and
          # https://github.com/castwide/solargraph/pull/1244 are in, to read
          # a record as a Record, in 1104's object-building translation:
          # fields = type.all_fields.transform_values { |(field, _)| to_type(field, type_alias_decls, expanding_aliases) }
          # ComplexType::UniqueType::Record.new(fields, type.optional_fields.keys)
          # @sg-ignore flow sensitive typing should support case/when
          record_tag(type, type_alias_decls, expanding_aliases)
        when RBS::Types::Bases::Nil
          'nil'
        when RBS::Types::Bases::Void
          'void'
        when RBS::Types::Variable
          "#{Solargraph::ComplexType::GENERIC_TAG_NAME}<#{type.name}>"
        when RBS::Types::Bases::Self, RBS::Types::Bases::Instance
          'self'
        when RBS::Types::Bases::Top
          # `Top` is the most super superclass
          '::BasicObject'
        when RBS::Types::Intersection
          type.types.map { |member| type_to_tag(member, type_alias_decls, expanding_aliases) }.join(', ')
        when RBS::Types::Proc
          '::Proc'
        when RBS::Types::Alias
          # Expand so conformance checks see the members, not the name. A
          # generic alias falls back: args are not substituted, so expanding
          # would leak an unbound generic<T>.
          alias_name = type.name.to_s
          alias_decl = type_alias_decls[alias_name]
          if alias_decl.nil? || expanding_aliases.include?(alias_name) || !type.args.empty?
            type_tag(type.name, type.args, type_alias_decls, expanding_aliases)
          else
            # The alias body belongs to the alias's declaration, not the
            # use site, so its names stay rooted even when a core-less
            # environment left them relative.
            expanded = type_to_tag(alias_decl.type, type_alias_decls, expanding_aliases + [alias_name])
            ComplexType.try_parse(expanded).force_rooted.rooted_tags
          end
        when RBS::Types::ClassInstance, RBS::Types::Interface
          # `Interface` represents a mix-in module which can be considered a
          # subtype of a consumer of it
          type_tag(type.name, type.args, type_alias_decls, expanding_aliases)
        when RBS::Types::ClassSingleton
          # e.g., singleton(String) is the class object, Class<String>
          "::Class<#{type_tag(type.name, [], type_alias_decls, expanding_aliases)}>"
        when RBS::Types::Bases::Any
          'undefined'
        when RBS::Types::Bases::Bottom
          # `Bottom` is used in contexts where nothing will ever return
          # - e.g., it could be the return type of 'exit()' or 'raise'
          'bot'
        else
          Solargraph.logger.warn "Unrecognized RBS type: #{type.class} at #{type.location}"
          'undefined'
        end
      end

      # @param type_name [RBS::TypeName]
      # @param type_args [Enumerable<RBS::Types::Bases::Base>]
      # @param type_alias_decls [Hash{String => RBS::AST::Declarations::TypeAlias}]
      # @param expanding_aliases [Array<String>]
      # @return [String]
      def type_tag type_name, type_args = [], type_alias_decls = {}, expanding_aliases = []
        build_type(type_name, type_args, type_alias_decls, expanding_aliases).rooted_tags
      end

      # A record becomes a Hash of its literal keys to the union of its
      # field types, e.g. `{ name: String, ?port: Integer }` becomes
      # `Hash{:name, :port => String, Integer}`. Optional fields join the
      # union without nil, as with any key missing from a Hash.
      #
      # @param record [RBS::Types::Record]
      # @param type_alias_decls [Hash{String => RBS::AST::Declarations::TypeAlias}]
      # @param expanding_aliases [Array<String>]
      # @return [String]
      def record_tag record, type_alias_decls, expanding_aliases
        key_tags = record.all_fields.keys.map(&:inspect)
        value_tags = record.all_fields.values.map { |(t, _)| type_to_tag(t, type_alias_decls, expanding_aliases) }.uniq
        "::Hash{#{key_tags.join(', ')} => #{value_tags.join(', ')}}"
      end

      # @param type_name [RBS::TypeName]
      # @param type_args [Enumerable<RBS::Types::Bases::Base>]
      # @param type_alias_decls [Hash{String => RBS::AST::Declarations::TypeAlias}]
      # @param expanding_aliases [Array<String>]
      # @return [ComplexType::UniqueType]
      def build_type type_name, type_args = [], type_alias_decls = {}, expanding_aliases = []
        yard_base = RBS_TO_YARD_TYPE[type_name.relative!.to_s]
        base = yard_base || type_name.relative!.to_s
        rooted = !yard_base.nil? || type_name.absolute?
        params = type_args.map { |a| type_to_tag(a, type_alias_decls, expanding_aliases) }.map do |t|
          ComplexType.try_parse(t)
        end
        if base == 'Hash' && params.length == 2
          ComplexType::UniqueType.new(base, [params.first], [params.last], rooted: rooted, parameters_type: :hash)
        else
          ComplexType::UniqueType.new(base, [], params.reject(&:undefined?), rooted: rooted, parameters_type: :list)
        end
      end
    end
  end
end
