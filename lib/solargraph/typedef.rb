# frozen_string_literal: true

module Solargraph
  module Typedef
    autoload :Path,         'solargraph/typedef/path'
    autoload :Token,        'solargraph/typedef/token'
    autoload :Concrete,     'solargraph/typedef/concrete'
    autoload :Linker,       'solargraph/typedef/linker'
    autoload :Memoizer,     'solargraph/typedef/memoizer'
    autoload :Dictionary,   'solargraph/typedef/dictionary'
    autoload :Filter,       'solargraph/typedef/filter'
    autoload :Expansions,   'solargraph/typedef/expansions'
    autoload :Typeset,      'solargraph/typedef/typeset'
    autoload :VariableFlow, 'solargraph/typedef/variable_flow'

    # Convert a String to a Path or Token, build a Concrete from an Array,
    # and return a Path, Token, Concrete or Typeset as given.
    #
    # @overload tokenize(value)
    #   @param value [String, Path, Token]
    #   @return [Path, Token]
    # @overload tokenize(value)
    #   @param value [Concrete, Array<String, Path, Token, Concrete>]
    #   @return [Concrete]
    # @overload tokenize(value)
    #   @param value [String, Path, Token, Concrete, Typeset, Array<String, Path, Token, Concrete>]
    #   @return [Path, Token, Concrete, Typeset]
    def self.tokenize value
      case value
      when String
        convert value
      when Path, Token, Concrete, Typeset
        value
      when Array
        Typedef::Concrete.new(*value)
      else
        # @sg-ignore Need to type a method's parameters from its @overload tags
        raise "Invalid value #{value.inspect}"
      end
    end

    def self.memos
      @memos ||= Memoizer::Cache.new
    end

    class << self
      private

      # @param string [String]
      # @return [Path, Token]
      def convert string
        # @todo cleanup
        # rubocop:disable Lint\DuplicateBranch
        case string
        when 's'
          Path::ROOT
        when *Token::RESERVED_NAMES
          Token.new(string)
        # @todo Should interfaces (e.g, `_Each`) be paths?
        #   (Probably)
        when /^(::)?[A-Z_][A-Za-z_(::)]*?/
          Path.new(string)
        when /^generic<[A-Za-z\d_]*>$/
          Token.new(string)
        when /^?[a-z\d_]*?$/
          Token.new(string)
        when /^"?[a-z\d_]*?"$/
          Token.new(string)
        when /^:?[a-z\d_]*?$/
          Token.new(string)
        # @todo How to handle integers?
        when /^\d+$/
          Token.new(string)
        else
          raise "Invalid Typedef token string: #{string.inspect}"
        end
        # rubocop:enable Lint\DuplicateBranch
      end
    end
  end
end
