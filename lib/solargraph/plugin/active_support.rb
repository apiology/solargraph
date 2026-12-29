# frozen_string_literal: true

module Solargraph
  module Plugin
    class ActiveSupport < Base
      ATTRIBUTE_NAME = /\A[_A-Za-z]\w*\z/

      def addon
        return EMPTY_ADDON unless gem_names.include?('activesupport')

        Addon.new(pins: classmethod_pins + attribute_pins)
      end

      private

      # @return [Array<Pin::Base>]
      # @sg-ignore https://github.com/castwide/solargraph/pull/1476
      def classmethod_pins
        (pins_by_class(Pin::Namespace) + panel.external_pins.grep(Pin::Namespace)).flat_map do |pin|
          # @sg-ignore https://github.com/apiology/solargraph/pull/437
          fqns = panel.api_map.qualify(pin.path, *pin.gates)
          # @sg-ignore https://github.com/apiology/solargraph/pull/437
          next unless pin.path && !pin.path.empty?
          next unless fqns
          includes = ancestry(fqns)
          extends = includes.filter_map do |inc|
            next if panel.api_map.get_path_pins("#{inc}::ClassMethods").empty?
            Pin::Reference::Extend.new(name: "#{inc}::ClassMethods", closure: pin)
          end
          extends + includes.select { |inc| concern?(inc) }.flat_map { |inc| concern_class_pins(inc, pin) }
        end
        .compact
      end

      # @param fqns [String]
      # @param result [Array<String>]
      # @return [Array<String>]
      def ancestry fqns, result = []
        panel.api_map
             .get_includes(fqns)
             .filter_map { |inc| panel.api_map.qualify(inc.name, *inc.gates) }
             .each do |inc|
               next if result.include?(inc)

               result.push inc
               ancestry(inc, result)
             end
        result
      end

      # The class side of a concern applies to its includer: methods
      # defined on the concern itself (e.g., in a +class_methods+ block)
      # and modules it extends (e.g., in an +included+ block).
      #
      # @param path [String] the concern's path
      # @param closure [Pin::Closure, nil] the includer
      # @return [Array<Pin::Base>]
      def concern_class_pins path, closure
        return [] if closure.nil?

        extends = (extend_pins_by_namespace[path] || []).reject { |ext| concern_reference?(ext) }.map do |ext|
          resolved = resolve_reference(ext)
          Pin::Reference::Extend.new(name: resolved ? "::#{resolved}" : ext.name, closure: closure)
        end
        methods = (class_method_pins_by_namespace[path] || []).map do |meth|
          meth.dup.tap { |copy| copy.closure = closure }
        end
        extends + methods
      end

      # @param path [String]
      # @return [Boolean]
      def concern? path
        (extend_pins_by_namespace[path] || []).any? { |ext| concern_reference?(ext) }
      end

      # @param ext [Pin::Reference::Extend]
      # @return [Boolean]
      def concern_reference? ext
        resolve_reference(ext) == 'ActiveSupport::Concern' || ext.name.delete_prefix('::') == 'ActiveSupport::Concern'
      end

      # @return [Hash{String => Array<Pin::Reference::Extend>}]
      def extend_pins_by_namespace
        @extend_pins_by_namespace ||= (panel.pins + panel.external_pins).grep(Pin::Reference::Extend)
                                                                        .group_by { |ext| ext.closure&.path.to_s }
      end

      # @return [Hash{String => Array<Pin::Method>}]
      def class_method_pins_by_namespace
        @class_method_pins_by_namespace ||= (panel.pins + panel.external_pins)
                                            .select { |pin| pin.is_a?(Pin::Method) && pin.scope == :class }
                                            .group_by(&:namespace)
      end

      # @return [Set<String>]
      def namespace_paths
        @namespace_paths ||= (panel.pins + panel.external_pins).grep(Pin::Namespace).to_set(&:path)
      end

      # Resolve a mixin's module name lexically from its namespace.
      #
      # @param ref [Pin::Reference]
      # @return [String, nil]
      def resolve_reference ref
        return ref.name.delete_prefix('::') if ref.name.start_with?('::')

        parts = ref.closure&.path.to_s.split('::')
        candidates = parts.length.downto(0).map { |len| [*parts.first(len), ref.name].join('::') }
        candidates.find { |candidate| namespace_paths.include?(candidate) }
      end

      # @return [Array<Pin::Method>]
      def attribute_pins
        panel.source_maps.flat_map { |map| map.calls(:class_attribute, :mattr_accessor, :cattr_accessor, :mattr_reader, :cattr_reader, :mattr_writer, :cattr_writer, :config_accessor) }
             .select { |call| call.closure.is_a?(Pin::Namespace) }
             .flat_map { |call| generate_call_pins(call) }
             .compact
      end

      # @param call [SourceMap::Call]
      # @return [Array<Pin::Method>, nil]
      def generate_call_pins call
        link = call.chain.links.last
        return [] unless link.is_a?(Source::Chain::Call)

        options = option_hash(link.arguments.last)
        method_names = link.arguments.map { |arg| arg.links.last }.grep(Source::Chain::Literal).map(&:value).compact
                           .grep(ATTRIBUTE_NAME)
        case link.word
        when 'class_attribute'
          class_suffixes = ['', '=']
          class_suffixes.push '?' if options[:instance_predicate]
          instance_suffixes = []
          instance_suffixes.push '' if options[:instance_accessor] && options[:instance_reader]
          instance_suffixes.push '=' if options[:instance_accessor] && options[:instance_writer]
          instance_suffixes.push '?' if options[:instance_accessor] && options[:instance_predicate]
          method_names.flat_map { |name| method_pins(name, class_suffixes, instance_suffixes, call) }
        when 'mattr_accessor', 'cattr_accessor', 'config_accessor'
          class_suffixes = ['', '=']
          instance_suffixes = []
          instance_suffixes.push '' if options[:instance_accessor] && options[:instance_reader]
          instance_suffixes.push '=' if options[:instance_accessor] && options[:instance_writer]
          method_names.flat_map { |name| method_pins(name, class_suffixes, instance_suffixes, call) }
        when 'mattr_reader', 'cattr_reader'
          class_suffixes = ['']
          instance_suffixes = []
          instance_suffixes.push '' if options[:instance_accessor] && options[:instance_reader]
          method_names.flat_map { |name| method_pins(name, class_suffixes, instance_suffixes, call) }
        when 'mattr_writer', 'cattr_writer'
          class_suffixes = ['=']
          instance_suffixes = []
          instance_suffixes.push '=' if options[:instance_accessor] && options[:instance_writer]
          method_names.flat_map { |name| method_pins(name, class_suffixes, instance_suffixes, call) }
        end
      end

      # @param args [Source::Chain, nil]
      # @param args [Source::Chain]
      # @return [Hash{Symbol => Object}]
      def option_hash args
        defaults = {
          instance_reader: true,
          instance_writer: true,
          instance_accessor: true,
          instance_predicate: true
        }
        return defaults unless args

        kwargs = Parser::ParserGem::NodeMethods.convert_hash(args.node)
                                               .select { |_, val| val.literal? }
                                               # @sg-ignore Unresolved call to value on Solargraph::Source::Chain::Link, nil
                                               .transform_values { |val| val.links.last.value }
        return defaults unless kwargs.is_a?(Hash)
        defaults.merge(kwargs)
      end

      # @param call [SourceMap::Call]
      # @param name [String]
      # @param class_suffixes [Array<String>]
      # @param instance_suffixes [Array<String>]
      # @return [Array<Pin::Method>]
      def method_pins name, class_suffixes, instance_suffixes, call
        closure = call.closure
        node = call.chain.node
        range = node && Solargraph::Range.from_node(node)
        return [] unless closure && node && range

        comments = call.source_map.source.comments_for(node)
        location = Solargraph::Location.new(closure.filename, range)
        class_suffixes.map do |sfx|
          Pin::Method.new(name: "#{name}#{sfx}", closure: closure, scope: :class, attribute: true, location: location, comments: comments).tap do |pin|
            next unless sfx == '='
            pin.parameters.push Pin::Parameter.new(name: 'value', closure: pin)
          end
        end +
          instance_suffixes.map do |sfx|
            Pin::Method.new(name: "#{name}#{sfx}", closure: closure, scope: :instance, attribute: true, location: location, comments: comments).tap do |pin|
              next unless sfx == '='
              pin.parameters.push Pin::Parameter.new(name: 'value', closure: pin)
            end
          end
      end
    end
  end
end
