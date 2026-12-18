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

        # @sg-ignore https://github.com/castwide/solargraph/pull/1507
        pool_size = Concurrent.processor_count
        # @sg-ignore https://github.com/castwide/solargraph/pull/1507
        pool = Concurrent::FixedThreadPool.new(pool_size)
        time = Benchmark.measure do
          futures = metagems.map do |metagem|
            # @sg-ignore https://github.com/castwide/solargraph/pull/1507
            Concurrent::Promises.future_on(pool, metagem) do |mg|
              uncache mg, plugins if rebuild
              load mg, plugins
            end
          end
          # Waiting in order re-raises the first gem's failure in this
          # thread, matching the serial loop this replaces.
          futures.each(&:value!)
          # @sg-ignore https://github.com/castwide/solargraph/pull/1507
          pool.shutdown
          # @sg-ignore https://github.com/castwide/solargraph/pull/1507
          pool.wait_for_termination
        ensure
          # A raise or a caller's timeout skips the shutdown above; stop the
          # workers rather than leave them mapping gems in the background.
          # @sg-ignore https://github.com/castwide/solargraph/pull/1507
          pool.kill
        end

        milliseconds = (time.real * 1000).round
        # @sg-ignore Gem source pin without @return shadows RBS return type (Benchmark::Tms#real)
        return unless out && milliseconds > SLOW_BATCH_MS

        out.puts "Built #{metagems.length} gems in #{milliseconds} ms in #{pool_size} threads"
      end

      private

      def plugin_metagems
        @plugin_metagems ||= plugins.map do |plugin|
          gem = ::Gem::Specification.find_by_name(plugin)
          Metagem.from_specification(gem)
        rescue ::Gem::MissingSpecError => _e
          Solargraph.logger.warn "Failed to load plugin #{plugin}"
          nil
        end.compact
      end

      def plugin_directories
        plugin_metagems.select(&:cacheable?).map(&:cache_name)
      end

      def plugins_cacheable?
        plugin_metagems.all?(&:cacheable?)
      end

      def with_yard
        code_objects = Yardoc.load!(metagem)
        yard_pins = YardMap::Mapper.new(code_objects, metagem).map
        rbs_pins = RbsMap::Gem.pins(metagem)
        RbsMap::Helpers.combine(yard_pins, rbs_pins)
      end

      def without_yard
        files = metagem.require_paths.flat_map { |path| Dir.glob(File.join(metagem.full_path, path, '**', '*.rb')) }
        source_maps = files.map { |file| Solargraph::SourceMap.load(file) }

        # Generating an ApiMap is necessary for processing macros
        bench = Bench.new(source_maps: source_maps)
        api_map = ApiMap.new.catalog(bench)
        source_pins = api_map.pins - ApiMap.core_pins - api_map.external.pins

        rbs_pins = RbsMap::Gem.pins(metagem)
        RbsMap::Helpers.combine(source_pins, rbs_pins)
      end
    end
  end
end
