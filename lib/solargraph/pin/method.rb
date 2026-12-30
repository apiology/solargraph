# frozen_string_literal: true

module Solargraph
  module Pin
    # The base class for method and attribute pins.
    #
    class Method < Callable
      include Solargraph::Parser::NodeMethods

      # Matches the prefix of an inline RBS method type, either `#: () -> T`
      # or `# @rbs () -> T`. Other `@rbs` forms, such as `@rbs x: Integer`,
      # are not method types.
      INLINE_RBS_PREFIX = /\A(?:: |@rbs\s+(?=[(\[{]|\?\{|->))/
      private_constant :INLINE_RBS_PREFIX

      # @return [::Symbol] :public, :private, or :protected
      attr_reader :visibility

      attr_writer :signatures

      # @return [Parser::AST::Node]
      attr_reader :node

      # @param visibility [::Symbol] :public, :protected, or :private
      # @param explicit [Boolean]
      # @param block [Pin::Signature, nil, :undefined]
      # @param node [Parser::AST::Node, nil]
      # @param attribute [Boolean]
      # @param signatures [::Array<Signature>, nil]
      # @param anon_splat [Boolean]
      # @param context [ComplexType, ComplexType::UniqueType, nil]
      # @param overloading [Boolean] true for an RBS `def m: ... | ...` that adds to an earlier declaration's overloads
      # @param [Hash{Symbol => Object}] splat
      def initialize visibility: :public, explicit: true, block: :undefined, node: nil, attribute: false, signatures: nil, anon_splat: false,
                     context: nil, overloading: false, **splat
        super(**splat)
        @visibility = visibility
        @explicit = explicit
        @block = block
        @node = node
        @attribute = attribute
        @signatures = signatures
        @anon_splat = anon_splat
        @context = context if context
        @overloading = overloading
      end

      # The class or module this method is defined on: self's namespace
      # where the def appears, which a class_eval block can change.
      #
      # @return [String]
      def namespace
        here = closure
        here ? here.self_namespace : ''
      end

      # @return [String]
      def self_namespace
        namespace
      end

      # @param other [Pin::Method]
      # @return [::Symbol]
      def combine_visibility other
        if dodgy_visibility_source? && !other.dodgy_visibility_source?
          other.visibility
        elsif other.dodgy_visibility_source? && !dodgy_visibility_source?
          visibility
        else
          assert_same(other, :visibility)
        end
      end

      # @param other [self]
      # @param attrs [Hash{::Symbol => Object}]
      # @param api_map [ApiMap, nil] when given, signatures compare parameter
      #   types qualified from +gates+, so two spellings of one class match
      # @param gates [::Array<String>]
      #
      # @return [self]
      def combine_with other, attrs = {}, api_map: nil, gates: []
        priority_choice = choose_priority(other)
        return priority_choice unless priority_choice.nil?

        sigs = combine_signatures(other, parameter_type_key(api_map, gates))
        parameters = if sigs.length.positive?
                       [].freeze
                     else
                       choose(other, :parameters).clone.freeze
                     end
        new_attrs = {
          visibility: combine_visibility(other),
          explicit: explicit? || other.explicit?,
          block: combine_blocks(other),
          node: choose_node(other, :node),
          attribute: prefer_rbs_location(other, :attribute?),
          parameters: parameters,
          signatures: sigs,
          anon_splat: assert_same(other, :anon_splat?),
          return_type: nil # pulled from signatures on first call
        }.merge(attrs)
        super(other, new_attrs)
      end

      # @param other [Pin::Method]
      def == other
        super && other.node == node
      end

      def transform_types &transform
        # @todo 'super' alone should work here I think, but doesn't typecheck at level typed
        m = super(&transform)
        m.signatures = m.signatures.map do |sig|
          sig.transform_types(&transform)
        end
        m.block = block&.transform_types(&transform)
        m.reset_generated!
        m
      end

      # @return [void]
      def reset_generated!
        super
        unless signatures.empty?
          @block = :undefined
          []
        end
        block&.reset_generated!
        @signatures&.each(&:reset_generated!)
        nil
      end

      def all_rooted?
        super && parameters.all?(&:all_rooted?) && (!block || block&.all_rooted?) && signatures.all?(&:all_rooted?)
      end

      # @param signature [Pin::Signature]
      # @return [Pin::Method]
      def with_single_signature signature
        m = proxy signature.return_type
        m.reset_generated!
        # @todo populating the single parameters/return_type/block
        #   arguments here seems to be needed for some specs to pass,
        #   even though we have a signature with the same information.
        #   Is this a problem for RBS-populated methods, which don't
        #   populate these three?
        m.parameters = signature.parameters
        m.return_type = signature.return_type
        m.block = signature.block
        m.signatures = [signature]
        m
      end

      def block?
        !block.nil?
      end

      # @sg-ignore flow sensitive typing needs to remove literal with
      #   this unless block
      # @return [Pin::Signature, nil]
      def block
        return @block unless @block == :undefined
        @block = signatures.first&.block
      end

      def completion_item_kind
        attribute? ? Solargraph::LanguageServer::CompletionItemKinds::PROPERTY : Solargraph::LanguageServer::CompletionItemKinds::METHOD
      end

      def symbol_kind
        attribute? ? Solargraph::LanguageServer::SymbolKinds::PROPERTY : LanguageServer::SymbolKinds::METHOD
      end

      def return_type
        @return_type ||= return_type_from_inline_rbs || ComplexType.new(signatures.map(&:return_type).flat_map(&:items))
      end

      # @param parameters [::Array<Parameter>]
      # @param return_type [ComplexType, nil]
      # @param tag_docstring [YARD::Docstring] source of @yieldparam/@yieldreturn tags; pass an @overload tag's own docstring here
      # @return [Signature]
      def generate_signature parameters, return_type, tag_docstring = docstring
        # @type [Pin::Signature, nil]
        block = nil
        yieldparam_tags = tag_docstring.tags(:yieldparam)
        yieldreturn_tags = tag_docstring.tags(:yieldreturn)
        generics = docstring.tags(:generic).map(&:name)
        needs_block_param_signature =
          parameters.last&.block? || !yieldreturn_tags.empty? || !yieldparam_tags.empty?
        if needs_block_param_signature
          yield_parameters = yieldparam_tags.map do |p|
            name = p.name
            decl = :arg
            if name
              decl = select_decl(name, false)
              name = clean_param(name)
            end
            Pin::Parameter.new(
              location: location,
              closure: self,
              comments: p.text,
              name: name,
              decl: decl,
              presence: location&.range,
              return_type: ComplexType.try_parse(*p.types),
              source: source
            )
          end
          yield_return_type = ComplexType.try_parse(*yieldreturn_tags.flat_map(&:types))
          block = Signature.new(generics: generics, parameters: yield_parameters, return_type: yield_return_type, source: source,
                                closure: self, location: location, type_location: type_location)
        end
        signature = Signature.new(generics: generics, parameters: parameters, return_type: return_type, block: block, closure: self, source: source,
                                  location: location, type_location: type_location)
        block.closure = signature if block
        signature
      end

      # @return [::Array<Signature>]
      def signatures
        @signatures ||= if inline_rbs.empty?
                          signatures_from_yard
                        else
                          signatures_from_inline_rbs
                        end
      end

      # @param return_type [ComplexType]
      # @return [self]
      def proxy_with_signatures return_type
        out = proxy return_type
        out.signatures = out.signatures.map { |sig| sig.proxy return_type }
        out
      end

      # @return [String, nil]
      def detail
        # This property is not cached in an instance variable because it can
        # change when pins get proxied.
        detail = String.new
        detail += if signatures.length > 1
                    '(*) '
                  else
                    "(#{signatures.first.parameters.map(&:full).join(', ')}) " unless signatures.first.parameters.empty?
                  end.to_s
        # @sg-ignore Need to add nil check here
        unless return_type.undefined?
          detail += "=#{if probed?
                          '~'
                        else
                          (proxied? ? '^' : '>')
                        end} #{return_type}"
        end
        detail.strip!
        return nil if detail.empty?
        detail
      end

      # @return [::Array<Hash>]
      def signature_help
        @signature_help ||= signatures.map do |sig|
          {
            label: "#{name}(#{sig.parameters.map(&:full).join(', ')})",
            documentation: documentation
          }
        end
      end

      def inner_desc
        # ensure the signatures line up when logged
        if signatures.length > 1
          path + " \n#{to_rbs}\n"
        else
          super
        end
      end

      def to_rbs
        return nil if signatures.empty?

        rbs = "def #{name}: #{signatures.first.to_rbs}"
        # @sg-ignore Need to add nil check here
        signatures[1..].each do |sig|
          rbs += "\n"
          rbs += (' ' * (4 + name.length))
          rbs += "| #{name}: #{sig.to_rbs}"
        end
        rbs
      end

      def path
        @path ||= "#{namespace}#{scope == :instance ? '#' : '.'}#{name}"
      end

      # @return [String]
      def method_name
        name
      end

      def typify api_map
        logger.debug do
          # @sg-ignore Need to add nil check here
          "Method#typify(self=#{self}, binder=#{binder}, closure=#{closure}, context=#{context.rooted_tags}, return_type=#{return_type.rooted_tags}) - starting"
        end
        decl = if macro_names?
          types = macro_names.flat_map do |mac|
            directive = api_map.named_macro(mac)
            next unless directive
            macro = Solargraph::YardMap::Macro.from_directive(directive, self)
            expanded = macro.macro_object.expand([name, *parameter_names])
            docstring = Solargraph::Source.parse_docstring(expanded).to_docstring
            docstring.tags(:return).flat_map(&:types)
          end
          ComplexType.try_parse(*types)
        else
          super
        end
        unless decl.undefined?
          logger.debug do
            "Method#typify(self=#{self}, binder=#{binder}, closure=#{closure}, context=#{context}) => #{decl.rooted_tags.inspect} - decl found"
          end
          return decl
        end
        type = see_reference(api_map) || typify_from_super(api_map)
        logger.debug { "Method#typify(self=#{self}) - type=#{type&.rooted_tags.inspect}" }
        unless type.nil?
          # @sg-ignore Need to add nil check here
          qualified = type.qualify(api_map, *closure.gates)
          logger.debug { "Method#typify(self=#{self}) => #{qualified.rooted_tags.inspect}" }
          return qualified
        end
        super
      end

      def documentation
        if @documentation.nil?
          method_docs ||= super || ''
          param_tags = docstring.tags(:param)
          unless param_tags.nil? || param_tags.empty?
            method_docs += "\n\n" unless method_docs.empty?
            method_docs += "Params:\n"
            lines = []
            param_tags.each do |p|
              l = "* #{p.name}"
              l += " [#{escape_brackets(p.types.join(', '))}]" unless p.types.nil? || p.types.empty?
              l += " #{p.text}"
              lines.push l
            end
            method_docs += lines.join("\n")
          end
          yieldparam_tags = docstring.tags(:yieldparam)
          unless yieldparam_tags.nil? || yieldparam_tags.empty?
            method_docs += "\n\n" unless method_docs.empty?
            method_docs += "Block Params:\n"
            lines = []
            yieldparam_tags.each do |p|
              l = "* #{p.name}"
              l += " [#{escape_brackets(p.types.join(', '))}]" unless p.types.nil? || p.types.empty?
              l += " #{p.text}"
              lines.push l
            end
            method_docs += lines.join("\n")
          end
          yieldreturn_tags = docstring.tags(:yieldreturn)
          unless yieldreturn_tags.empty?
            method_docs += "\n\n" unless method_docs.empty?
            method_docs += "Block Returns:\n"
            lines = []
            yieldreturn_tags.each do |r|
              l = '*'
              l += " [#{escape_brackets(r.types.join(', '))}]" unless r.types.nil? || r.types.empty?
              l += " #{r.text}"
              lines.push l
            end
            method_docs += lines.join("\n")
          end
          return_tags = docstring.tags(:return)
          unless return_tags.empty?
            method_docs += "\n\n" unless method_docs.empty?
            method_docs += "Returns:\n"
            lines = []
            return_tags.each do |r|
              l = '*'
              l += " [#{escape_brackets(r.types.join(', '))}]" unless r.types.nil? || r.types.empty?
              l += " #{r.text}"
              lines.push l
            end
            method_docs += lines.join("\n")
          end
          method_docs += "\n\n" unless method_docs.empty?
          method_docs += "Visibility: #{visibility}"
          @documentation = method_docs
          concat_example_tags
        end
        @documentation.to_s
      end

      def explicit?
        @explicit
      end

      # False for method pins synthesized from a class-body statement rather than parsed from a def.
      #
      # @return [Boolean]
      def body?
        !attribute?
      end

      def attribute?
        @attribute
      end

      # True when this pin's signatures add to, rather than replace,
      # those of an earlier declaration of the same method.
      #
      # @return [Boolean]
      def overloading?
        !!@overloading
      end

      # @param signatures [::Array<Signature>]
      # @return [self]
      def with_signatures signatures
        m = proxy ComplexType.new(signatures.map(&:return_type).flat_map(&:items).uniq)
        m.reset_generated!
        m.signatures = signatures
        m
      end

      # @parm other [self]
      def nearly? other
        super &&
          # @sg-ignore https://github.com/castwide/solargraph/pull/1050
          parameters == other.parameters &&
          # @sg-ignore https://github.com/castwide/solargraph/pull/1050
          scope == other.scope &&
          # @sg-ignore https://github.com/castwide/solargraph/pull/1050
          visibility == other.visibility
      end

      def probe api_map
        attribute? ? infer_from_iv(api_map) : infer_from_return_nodes(api_map)
      rescue FileNotFoundError
        # @todo Necessary for pins from source maps that are not part of the workspace
        ComplexType::UNDEFINED
      end

      # @return [::Array<Pin::Signature>]
      def overloads
        # Ignore overload tags with nil parameters. If it's not an array, the
        # tag's source is likely malformed.

        # @param tag [YARD::Tags::OverloadTag]
        @overloads ||= docstring.tags(:overload).select(&:parameters).map do |tag|
          Pin::Signature.new(
            generics: generics,
            # @param src [Array(String, String)]
            parameters: tag.parameters.map do |src|
              name, decl = parse_overload_param(src.first)
              Pin::Parameter.new(
                location: location,
                closure: self,
                comments: tag.docstring.all.to_s,
                name: name,
                decl: decl,
                presence: location&.range,
                return_type: param_type_from_name(tag, src.first),
                source: :overloads
              )
            end,
            closure: self,
            return_type: ComplexType.try_parse(*tag.docstring.tags(:return).flat_map(&:types)),
            source: :overloads
          )
        end
        @overloads
      end

      def anon_splat?
        @anon_splat
      end

      # @param api_map [ApiMap]
      # @return [self]
      def resolve_ref_tag api_map
        return self if @resolved_ref_tag

        @resolved_ref_tag = true
        return self unless docstring.ref_tags.any?
        docstring.ref_tags.each do |tag|
          ref = if tag.owner.to_s.start_with?(/[#.]/)
                  api_map.get_methods(namespace)
                         .select { |pin| pin.path.end_with?(tag.owner.to_s) }
                         .first
                else
                  # @todo Resolve relative namespaces
                  api_map.get_path_pins(tag.owner.to_s).first
                end
          next unless ref

          docstring.add_tag(*ref.docstring.tags(:param))
        end
        self
      end

      # @param api_map [ApiMap]
      # @return [Array<Pin::Method>]
      def rest_of_stack api_map
        api_map.get_method_stack(method_namespace, method_name, scope: scope).reject { |pin| pin.path == path }
      end

      protected

      attr_writer :block, :signature_help, :documentation, :return_type

      def dodgy_visibility_source?
        # as of 2025-03-12, the RBS generator used for
        # e.g. activesupport did not understand 'private' markings
        # inside 'class << self' blocks, but YARD did OK at it
        # @sg-ignore Need to add nil check here
        (source == :rbs && scope == :class && type_location&.filename&.include?('generated') && return_type.undefined?) ||
          # YARD's RBS generator seems to miss a lot of should-be protected instance methods
          (source == :rbs && scope == :instance && namespace.start_with?('YARD::')) ||
          # private on attr_readers seems to be broken in Prism's auto-generator script
          (source == :rbs && scope == :instance && namespace.start_with?('Prism::')) ||
          # The RBS for the RBS gem itself seems to use private as a
          # 'is this a public API' concept, more aggressively than the
          # actual code.  Let's respect that and ignore the actual .rb file.
          (source == :yardoc && scope == :instance && namespace.start_with?('RBS::'))
      end

      private

      # @param api_map [ApiMap, nil]
      # @param gates [::Array<String>]
      # @return [Proc, nil] the type a parameter type is compared as, or nil
      #   to compare it as written
      def parameter_type_key api_map, gates
        return nil unless api_map

        # @type [Hash{ComplexType, ComplexType::UniqueType => ComplexType, ComplexType::UniqueType}]
        keys = {}.compare_by_identity
        # @param type [ComplexType, ComplexType::UniqueType]
        lambda do |type|
          keys[type] ||= begin
            qualified = type.qualify(api_map, *gates)
            # an unresolved name qualifies to undefined, which would match any type
            undefined_count(qualified) > undefined_count(type) ? type : qualified
          end
        end
      end

      # @param type [ComplexType, ComplexType::UniqueType]
      # @return [Integer]
      # @sg-ignore https://github.com/ruby/rbs/issues/2868
      def undefined_count type
        type.items.sum do |item|
          (item.undefined? ? 1 : 0) + item.all_params.sum { |param| undefined_count(param) }
        end
      end

      # @param other [Pin::Method]
      # @param type_key [Proc, nil]
      # @return [Array<Pin::Signature>]
      def combine_signatures other, type_key
        all_undefined = signatures.all? { |sig| !sig.return_type&.defined? }
        other_all_undefined = other.signatures.all? { |sig| !sig.return_type&.defined? }
        if all_undefined && !other_all_undefined
          other.signatures
        elsif other_all_undefined && !all_undefined
          signatures
        else
          combine_signatures_by_type_arity(*signatures, *other.signatures, type_key: type_key)
        end
      end

      # Merges signatures that declare the same parameter types, so the
      # result keeps the ability to choose a return type from argument
      # types (RBS distinguishes overloads by type, not just arity). A
      # signature that leaves parameter types undefined is merged into
      # the one fully typed signature it is compatible with, if exactly
      # one exists. The result does not depend on the order of
      # +signature_pins+.
      #
      # @param signature_pins [Array<Pin::Signature>]
      # @param type_key [Proc, nil] see #parameter_type_key
      #
      # @return [Array<Pin::Signature>]
      def combine_signatures_by_type_arity *signature_pins, type_key: nil
        # @type [Hash{Array => Pin::Signature}]
        by_type_arity = signature_pins.group_by { |sig| sig.type_arity(&type_key) }.transform_values do |same|
          same.reduce { |memo, sig| combine_signature(memo, sig, type_key) }
        end
        merged = by_type_arity.values
        # @type [Hash{Pin::Signature => Pin::Signature}]
        targets = {}.compare_by_identity
        merged.each do |general|
          candidates = merged.select { |specific| fully_typed?(specific) && refines?(specific, general, type_key) }
          targets[general] = candidates.fetch(0) if candidates.length == 1
        end
        merged.reject { |sig| targets.key?(sig) }.map do |specific|
          # @param memo [Pin::Signature]
          # @param general [Pin::Signature]
          targets.select { |_, target| target.equal?(specific) }.keys.reduce(specific) do |memo, general|
            # the typed signature's parameters stand: undefined says nothing
            combine_signature(memo, general, type_key, parameters: memo.parameters)
          end
        end
      end

      # @param memo [Pin::Signature]
      # @param sig [Pin::Signature]
      # @param type_key [Proc, nil] see #parameter_type_key
      # @param attrs [Hash{::Symbol => Object}]
      # @return [Pin::Signature]
      def combine_signature memo, sig, type_key, attrs = {}
        return memo.combine_with(sig, attrs) unless type_key

        return_type = memo.combine_return_type(sig)
        # one class spelled two ways, e.g. YARD's Range and RBS's ::Parser::Source::Range, is one return type
        items = return_type.items.group_by { |item| type_key.call(item) }.values.map do |same|
          same.find(&:rooted?) || same.first
        end
        memo.combine_with(sig, { return_type: ComplexType.new(items) }.merge(attrs))
      end

      # @param signature [Pin::Signature]
      def fully_typed? signature
        signature.blockless_parameters.none? { |param| param.return_type.undefined? }
      end

      # Whether +specific+ declares every parameter type +general+ does,
      # and more: each of +general+'s types is undefined or equal.
      #
      # @param specific [Pin::Signature]
      # @param general [Pin::Signature]
      # @param type_key [Proc, nil] see #parameter_type_key
      def refines? specific, general, type_key
        return false if specific.equal?(general) || specific.arity != general.arity
        return false unless specific.block&.type_arity(&type_key) == general.block&.type_arity(&type_key)

        # @param theirs [Pin::Parameter]
        # @param idx [Integer]
        general.blockless_parameters.map.with_index do |theirs, idx|
          next true if theirs.return_type.undefined?

          ours = specific.blockless_parameters.fetch(idx).return_type
          type_key ? type_key.call(theirs.return_type) == type_key.call(ours) : theirs.return_type == ours
        end.all?
      end

      # @param name [String]
      # @param asgn [Boolean]
      #
      # @return [::Symbol]
      def select_decl name, asgn
        if name.start_with?('**')
          :kwrestarg
        elsif name.start_with?('*')
          :restarg
        elsif name.start_with?('&')
          :blockarg
        elsif name.end_with?(':') && asgn
          :kwoptarg
        elsif name.end_with?(':')
          :kwarg
        elsif asgn
          :optarg
        else
          :arg
        end
      end

      # @param name [String]
      # @return [String]
      def clean_param name
        name.gsub(/[*&:]/, '')
      end

      # @param tag [YARD::Tags::OverloadTag]
      # @param name [String]
      #
      # @return [ComplexType]
      def param_type_from_name tag, name
        # @param t [YARD::Tags::Tag]
        param = tag.tags(:param).select { |t| t.name == name }.first
        return ComplexType::UNDEFINED unless param
        ComplexType.try_parse(*param.types)
      end

      # @return [ComplexType]
      def generate_complex_type
        tags = docstring.tags(:return).map(&:types).flatten.compact
        return ComplexType::UNDEFINED if tags.empty?
        ComplexType.try_parse(*tags)
      end

      # @param api_map [ApiMap]
      # @return [ComplexType, ComplexType::UniqueType, nil]
      def see_reference api_map
        # This should actually be an intersection type
        # @param ref [YARD::Tags::Tag, YARD::Tags::RefTag]
        docstring.ref_tags.each do |ref|
          # @sg-ignore ref should actually be an intersection type
          next unless ref.tag_name == 'return' && ref.owner
          # @sg-ignore should actually be an intersection type
          result = resolve_reference(ref.owner.to_s, api_map)
          return result unless result.nil?
        end
        match = comments.match(/^[ \t]*\(see (.*)\)/m)
        return nil if match.nil?
        # @sg-ignore Need to add nil check here
        resolve_reference match[1], api_map
      end

      # @return [String]
      def method_namespace
        namespace
      end

      # @param api_map [ApiMap]
      # @return [ComplexType, nil]
      def typify_from_super api_map
        stack = rest_of_stack api_map
        return nil if stack.empty?
        stack.each do |pin|
          # @sg-ignore Need to add nil check here
          return pin.return_type unless pin.return_type.undefined?
        end
        nil
      end

      # @param ref [String]
      # @param api_map [ApiMap]
      # @return [ComplexType, ComplexType::UniqueType, nil]
      def resolve_reference ref, api_map
        parts = ref.split(/[.#]/)
        if parts.first.empty? || parts.one?
          path = "#{namespace}#{ref}"
        else
          fqns = api_map.qualify(parts.first, *gates)
          return ComplexType::UNDEFINED if fqns.nil?
          # @sg-ignore Need to add nil check here
          path = fqns + ref[parts.first.length] + parts.last
        end
        pins = api_map.get_path_pins(path)
        pins.each do |pin|
          type = pin.typify(api_map)
          return type unless type.undefined?
        end
        nil
      end

      # @return [Parser::AST::Node, nil]
      def method_body_node
        return nil if node.nil?
        return node.children[1].children.last if node.type == :DEFN
        return node.children[2].children.last if node.type == :DEFS
        return node.children[2] if %i[def DEFS].include?(node.type)
        return node.children[3] if node.type == :defs
        nil
      end

      # @param api_map [ApiMap]
      # @return [ComplexType]
      def infer_from_return_nodes api_map
        return ComplexType::UNDEFINED if node.nil?
        result = []
        has_nil = false
        return ComplexType::NIL if method_body_node.nil?
        returns_from_method_body(method_body_node).each do |n|
          if n.nil? || %i[NIL nil].include?(n.type)
            has_nil = true
            next
          end
          rng = Range.from_node(n)
          next unless rng
          clip = api_map.clip_at(
            # @sg-ignore Need to add nil check here
            location.filename,
            rng.ending
          )
          # @sg-ignore Need to add nil check here
          chain = Solargraph::Parser.chain(n, location.filename)
          type = chain.infer(api_map, self, clip.locals)
          result.push type unless type.undefined?
        end
        result.push ComplexType::NIL if has_nil
        return ComplexType::UNDEFINED if result.empty?
        ComplexType.new(result.uniq)
      end

      # @param [ApiMap] api_map
      # @return [ComplexType]
      def infer_from_iv api_map
        types = []
        varname = "@#{name.gsub(/=$/, '')}"
        pins = api_map.get_instance_variable_pins(binder.namespace, binder.scope).select { |iv| iv.name == varname }
        pins.each do |pin|
          type = pin.typify(api_map)
          type = pin.probe(api_map) if type.undefined?
          types.push type if type.defined?
        end
        return ComplexType::UNDEFINED if types.empty?
        ComplexType.new(types.uniq)
      end

      # When YARD parses an overload tag, it includes rest modifiers in the parameters names.
      #
      # @param name [String]
      # @return [::Array(String, ::Symbol)]
      def parse_overload_param name
        # @todo this needs to handle mandatory vs not args, kwargs, blocks, etc
        if name.start_with?('**')
          [name[2..], :kwrestarg]
        elsif name.start_with?('*')
          [name[1..], :restarg]
        else
          [name, :arg]
        end
      end

      # @return [void]
      def concat_example_tags
        example_tags = docstring.tags(:example)
        return if example_tags.empty?
        @documentation += "\n\nExamples:\n\n```ruby\n"
        @documentation += example_tags.map do |tag|
          (tag.name && !tag.name.empty? ? "# #{tag.name}\n" : '') +
            "#{tag.text}\n"
        end
        .join("\n")
        .concat("```\n")
      end

      # @return [ComplexType, nil]
      def return_type_from_inline_rbs
        return nil if inline_rbs.empty?
        method_type = RBS::Parser.parse_method_type(inline_rbs)
        RbsTranslator.to_complex_type(method_type.type.return_type)
      rescue RBS::ParsingError
        nil
      end

      # @return [Array<Pin::Signature>]
      def signatures_from_inline_rbs
        method_type = RBS::Parser.parse_method_type(inline_rbs)
        [RbsTranslator.to_signature(method_type, self, parameter_names)]
      rescue RBS::ParsingError
        signatures_from_yard
      end

      # @return [Array<Pin::Signature>]
      def signatures_from_yard
        top_type = generate_complex_type
        result = []
        result.push generate_signature(parameters, top_type) if top_type.defined?
        # @param meth [Pin::Signature]
        # @param tag [YARD::Tags::OverloadTag]
        result.concat(overloads.zip(docstring.tags(:overload).select(&:parameters)).map { |meth, tag| generate_signature(meth.parameters, meth.return_type, tag.docstring) }) unless overloads.empty?
        result.push generate_signature(parameters, @return_type || ComplexType::UNDEFINED) if result.empty?
        result
      end

      # @return [String]
      def inline_rbs
        comments.lines
                .grep(INLINE_RBS_PREFIX)
                .map { |line| line.sub(INLINE_RBS_PREFIX, '').strip }
                .join("\n")
      end
    end
  end
end
