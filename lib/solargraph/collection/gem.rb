# frozen_string_literal: true

require 'benchmark'
require 'concurrent-ruby'

module Solargraph
  module Collection
    # Cacheable gem pins.
    #
    class Gem < Base
      include Logging

      # Only report timing for batches slow enough to be worth noticing.
      SLOW_BATCH_MS = 500

      attr_reader :metagem, :plugins

      @@path_source_cache = {}

      # @param metagem [Metagem]
      # @param plugins [Array<String>]
      def initialize metagem, plugins = []
        super()
        @metagem = metagem
        @plugins = plugins
      end

      def cache_file
        File.join CacheDir.gem_dir, *plugin_directories, "#{metagem.cache_name}.ser"
      end

      def load
        return super if metagem.cacheable? && plugins_cacheable?
        @@path_source_cache[metagem.full_path] ||= pins
      end

      def pins
        @pins ||= without_yard
      end

      def cacheable?
        plugins_cacheable? && metagem.cacheable?
      end

      # @param metagem [Metagem]
      # @param plugins [Array<String>]
      def self.cached? metagem, plugins = []
        coll = new(metagem, plugins)
        coll.cacheable? && File.exist?(coll.cache_file)
      end

      # Build the pin caches for several gems at once, one gem per thread.
      #
      # Each gem is independent - it parses its own yardoc and RBS and
      # writes its own cache file - so the batch scales with the machine
      # rather than running end to end. Building a cold bundle serially is
      # the dominant cost of a first run.
      #
      # @param gems [Enumerable<Metagem>]
      # @param out [IO, StringIO, nil] stream for the timing summary
      # @param plugins [Array<String>] workspace plugin names
      # @param rebuild [Boolean] discard existing caches and generate them again
      # @return [void]
      def self.load_all gems, out: nil, plugins: [], rebuild: false
        metagems = gems.to_a
        return if metagems.empty?

        pool_size = Concurrent.processor_count
        pool = Concurrent::FixedThreadPool.new(pool_size)
        time = Benchmark.measure do
          futures = metagems.map do |metagem|
            Concurrent::Promises.future_on(pool, metagem) do |mg|
              uncache mg, plugins if rebuild
              load mg, plugins
            end
          end
          # #value! re-raises in this thread if any gem failed, matching
          # the serial loop this replaces.
          Concurrent::Promises.zip(*futures).value!
          pool.shutdown
          pool.wait_for_termination
        ensure
          # A raise or a caller's timeout skips the shutdown above; stop the
          # workers rather than leave them mapping gems in the background.
          pool.kill
        end

        milliseconds = (time.real * 1000).round
        # @sg-ignore Gem source pin without @return shadows RBS return type (Benchmark::Tms#real)
        return unless out && milliseconds > SLOW_BATCH_MS

        out.puts "Built #{metagems.length} gems in #{milliseconds} ms in #{pool_size} threads"
      end

      private

      # @return [Array<Metagem>]
      def plugin_metagems
        @plugin_metagems ||= plugins.map do |plugin|
          gem = ::Gem::Specification.find_by_name(plugin)
          Metagem.from_specification(gem)
        rescue ::Gem::MissingSpecError => _e
          Solargraph.logger.warn "Failed to load plugin #{plugin}"
          nil
        end.compact
      end

      # @return [Array<String>]
      def plugin_directories
        plugin_metagems.select(&:cacheable?).map(&:cache_name)
      end

      def plugins_cacheable?
        plugin_metagems.all?(&:cacheable?)
      end

      # @return [Array<Pin::Base>]
      def with_yard
        code_objects = Yardoc.load!(metagem)
        yard_pins = YardMap::Mapper.new(code_objects, metagem).map
        rbs_pins = RbsMap::Gem.pins(metagem)
        RbsMap::Helpers.combine(yard_pins, rbs_pins)
      end

      # @return [Array<Pin::Base>]
      def without_yard
        dirs = metagem.require_paths +
               Convention.extra_source_paths(root: metagem.full_path, require_paths: metagem.require_paths)
        files = dirs.flat_map { |path| Dir.glob(File.join(metagem.full_path, path, '**', '*.rb')) }.uniq
        source_maps = files.map { |file| Solargraph::SourceMap.load(file) }

        # Generating an ApiMap is necessary for processing macros
        bench = Bench.new(source_maps: source_maps, workspace: Workspace.new(metagem: metagem))
        api_map = ApiMap.new.catalog(bench)
        source_pins = api_map.pins - ApiMap.core_pins - api_map.external.pins

        rbs_pins = RbsMap::Gem.pins(metagem)
        RbsMap::Helpers.combine(source_pins, rbs_pins)
      end
    end
  end
end
