# frozen_string_literal: true

require 'parallel_tests'
require 'bundler/setup'
require 'tmpdir'
require 'webmock/rspec'
require 'rspec_time_guard'
WebMock.disable_net_connect!(allow_localhost: true)
unless ENV['SIMPLECOV_DISABLED']
  # set up lcov reporting for undercover
  require 'simplecov'
  require 'undercover/simplecov_formatter'

  SimpleCov.start do
    cname = ENV.fetch('TEST_COVERAGE_COMMAND_NAME', 'ad-hoc')
    # Every parallel_tests worker writes the one resultset file under
    # cname, and SimpleCov keys that file by command name - so a name
    # shared across workers makes each overwrite the last, leaving only
    # the final worker's lines for collate and undercover to see. The
    # worker number keeps each one its own entry.
    worker = ENV['TEST_ENV_NUMBER'].to_s
    command_name worker.empty? ? cname : "#{cname}-#{worker}"
    new_dir = File.join('coverage', cname)
    coverage_dir new_dir

    add_filter(%r{^/spec/})
    add_filter('/Rakefile')
    # included via gemspec before we start, so can never be covered
    add_filter('lib/solargraph/version.rb')
    # off by default - feel free to set if you'd like undercover to
    # hold you to making a more thorough set of specs
    enable_coverage(:branch) if ENV['SOLARGRAPH_BRANCH_COVERAGE']
  end
end
PROJECT_DIRECTORY = File.expand_path('..', __dir__)

module ::RuboCop
  class Runner
    def run
      raise 'this should always be mocked'
    end
  end
end

RSpec.configure do |c|
  # Allow use of --only-failures with rspec, handy for local development
  c.example_status_persistence_file_path = 'rspec-examples.txt'
  c.before(:suite) do
    files = c.files_to_run
    banner = "PID (#{Process.pid}) #{files.count} files to run:"
    puts [banner, *files].join("\n\t")
  end
end
RspecTimeGuard.setup
RspecTimeGuard.configure do |config|
  config.global_time_limit_seconds = 300
  config.continue_on_timeout = false
end
require 'solargraph'

# Under parallel_tests every worker loads this file, so rake
# fixture_bundles installs these before the workers start.
unless ENV.key?('PARALLEL_TEST_GROUPS')
  %w[external_bundled_gem external_gemspec].each do |dir|
    Solargraph.with_clean_env do
      fixture = File.join('spec', 'fixtures', dir)
      Dir.chdir(fixture) { `bundle install` }
    end
  end
end

# Suppress logger output in specs (if possible)
def set_logging
  # execute any logging blocks to make sure they don't blow up
  Solargraph::Logging.logger.sev_threshold = Logger::DEBUG
  # ...but still suppress logger output in specs (if possible)
  return unless Solargraph::Logging.logger.respond_to?(:reopen) && !ENV.key?('SOLARGRAPH_LOG')
  Solargraph::Logging.logger.reopen(File::NULL)
  warn 'Logging set to null'
end

set_logging

# @param name [String]
# @param value [String]
def with_env_var name, value
  old_value = ENV.fetch(name, nil) # Store the old value
  ENV[name] = value # Set to new value

  begin
    yield # Execute the block
  ensure
    ENV[name] = old_value # Restore the old value
  end
end

# Cache the gems a catalog left unloaded, then catalog again to load them.
#
# @param api_map [Solargraph::ApiMap]
# @param bench [Solargraph::Bench]
# @return [Solargraph::ApiMap]
def cache_unloaded_gems api_map, bench
  plugins = api_map.workspace.config.plugins
  api_map.unloaded_gems.each { |metagem| Solargraph::Collection::Gem.load(metagem, plugins) }
  api_map.catalog bench
end

RSpec.configure do |config|
  # Enable flags like --only-failures and --next-failure
  config.example_status_persistence_file_path = 'tmp/rspec_status.txt'
end

def capture_stdout &block
  original_stdout = $stdout
  $stdout = StringIO.new
  begin
    block.call
    $stdout.string
  ensure
    $stdout = original_stdout
  end
end

def capture_both &block
  original_stdout = $stdout
  original_stderr = $stderr
  stringio = StringIO.new
  $stdout = stringio
  $stderr = stringio
  begin
    block.call
  ensure
    $stdout = original_stdout
    $stderr = original_stderr
  end
  stringio.string
end
