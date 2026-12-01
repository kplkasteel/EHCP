# Test tasks: unit, Specs, Azurite, local services, remote Specs

# Any HTTP response counts as ready, so unknown routes (404) on the mocks still pass.
def http_responding?(url)
  Net::HTTP.get_response(URI(url))
  true
rescue SystemCallError, IOError
  false
end

def wait_for_http(pid, name, url, timeout: 60)
  deadline = Time.now + timeout
  until http_responding?(url)
    abort "#{name} process exited before becoming ready." if Process.waitpid(pid, Process::WNOHANG)
    abort "#{name} not ready after #{timeout}s." if Time.now > deadline
    sleep 1
  end
end

AZURITE_PORTS = [10000, 10001, 10002].freeze

def port_open?(port)
  TCPSocket.new('127.0.0.1', port).close
  true
rescue SystemCallError, IOError
  false
end

# Starts Azurite (blob, queue, table) with the flags the Specs hook expects, unless all ports already answer.
def start_azurite(timeout: 60)
  open = AZURITE_PORTS.map { |port| port_open?(port) }
  return nil if open.all?
  abort 'Azurite is partially running. Stop the existing instance and rerun.' if open.any?

  args = ['--silent', '--skipApiVersionCheck',
          '--blobHost', '127.0.0.1', '--blobPort', '10000',
          '--queueHost', '127.0.0.1', '--queuePort', '10001',
          '--tableHost', '127.0.0.1', '--tablePort', '10002',
          '--location', File.join(Dir.tmpdir, 'ehcp-specs-azurite')]
  pid = if Gem.win_platform?
          Process.spawn('cmd', '/d', '/s', '/c', 'azurite', *args)
        else
          Process.spawn('azurite', *args)
        end

  deadline = Time.now + timeout
  until AZURITE_PORTS.all? { |port| port_open?(port) }
    abort 'Azurite exited before becoming ready.' if Process.waitpid(pid, Process::WNOHANG)
    abort "Azurite not ready after #{timeout}s." if Time.now > deadline
    sleep 1
  end
  pid
end
# The Processing function host (queue trigger) has no HTTP endpoint to poll for readiness, so just
# confirm it didn't crash immediately (missing func CLI, bad project, etc.) and give it a moment to
# start its worker process; Specs' own "wait for processing status" step already tolerates the rest.
def wait_for_processing(pid, grace: 6)
  deadline = Time.now + grace
  until Time.now > deadline
    abort 'Processing function host exited before becoming ready.' if Process.waitpid(pid, Process::WNOHANG)
    sleep 1
  end
end

# Starts the API, Processing host and both mock services. Returns { name => pid }.
def start_services
  {
    'API' => Process.spawn('func', 'start', '--dotnet-isolated', '--port', URI(BASE_URL).port.to_s, chdir: API_DIR),
    'Processing' => Process.spawn('func', 'start', chdir: PROCESSING_DIR),
    'MockGraph' => Process.spawn('func', 'start', '--dotnet-isolated', '--port', MOCK_GRAPH_PORT.to_s, chdir: MOCK_GRAPH_DIR),
    'MockExtraction' => Process.spawn('func', 'start', '--dotnet-isolated', '--port', MOCK_EXTRACTION_PORT.to_s, chdir: MOCK_EXTRACTION_DIR)
  }
end

def wait_for_services(pids)
  wait_for_http(pids['API'], 'API', "#{BASE_URL}/")
  wait_for_http(pids['MockGraph'], 'MockGraph', MOCK_GRAPH_URL)
  wait_for_http(pids['MockExtraction'], 'MockExtraction', MOCK_EXTRACTION_URL)
  wait_for_processing(pids['Processing'])
end

def stop_services(pids)
  pids.each_value { |pid| stop_process(pid) }
end

# Blocks until any service exits, then aborts so the caller's ensure stops the rest.
def watch_services(pids)
  loop do
    pids.each do |name, pid|
      abort "#{name} exited unexpectedly." if Process.waitpid(pid, Process::WNOHANG)
    end
    sleep 1
  end
end
desc 'Run unit and API tests'
task unit: :build do
  vso_set('UnitTestsStarted')
  trx = pipeline_run? ? ['--logger', 'trx', '--results-directory', 'tests/Ehcp.Tests/TestResults'] : []
  dotnet 'test', 'tests/Ehcp.Tests', '--no-build', *trx
end

desc 'Run the API (Azure Functions, port 5100) in the foreground'
task run: :build do
  Dir.chdir(API_DIR) { sh 'func', 'start', '--dotnet-isolated', '--port', URI(BASE_URL).port.to_s }
end

desc 'Run the Processing function host in the foreground'
task processing: :build do
  configure_environment
  Dir.chdir(PROCESSING_DIR) { sh 'func', 'start' }
end

desc 'Start API, Processing host, MockGraph and MockExtraction in the foreground; Ctrl+C stops them'
task up: :build do
  pids = start_services
  begin
    wait_for_services(pids)
    puts "Services ready: API #{BASE_URL}, MockGraph #{MOCK_GRAPH_URL}, MockExtraction #{MOCK_EXTRACTION_URL}. Ctrl+C to stop."
    watch_services(pids)
  rescue Interrupt
    nil
  ensure
    stop_services(pids)
  end
end

def clear_trx_results
  Dir.glob('tests/Ehcp.Specs/TestResults/*.trx').each { |file| File.delete(file) }
end

desc 'Run Reqnroll specs against already running services (see rake up)'
task specs: [:build, :env] do
  vso_set('SpecsStarted')
  ENV['EHCP_SKIP_HOST_BUILD'] = '1'
  clear_trx_results
  dotnet 'test', 'tests/Ehcp.Specs', '--no-build', '--settings', '.runsettings', '--filter', 'Category!=wip&Category!=todo',
    '--logger', 'trx', '--results-directory', 'tests/Ehcp.Specs/TestResults'
end

desc 'Run only @wip-tagged Reqnroll specs against already running services (see rake up)'
task wip: [:build, :env] do
  ENV['EHCP_SKIP_HOST_BUILD'] = '1'
  clear_trx_results
  dotnet 'test', 'tests/Ehcp.Specs', '--no-build', '--settings', '.runsettings', '--filter', 'Category=wip',
    '--logger', 'trx', '--results-directory', 'tests/Ehcp.Specs/TestResults'
end

desc 'Build, run unit tests, start Azurite, run Reqnroll specs (hook starts API and hosts), stop Azurite'
task go: :unit do
  azurite = start_azurite
  begin
    Rake::Task[:specs].invoke
  ensure
    stop_process(azurite) if azurite
  end
end
def run_remote_specs(*extra_args)
  outputs = deployment_outputs
  ENV['EHCP_TARGET'] = 'remote'
  ENV['Ehcp__BaseUrl'] = outputs['apiUrl']
  ENV['MockGraph__BaseUrl'] = outputs['mockGraphUrl']
  ENV['MockExtraction__BaseUrl'] = outputs['mockExtractionUrl']
  ENV['Cosmos__Endpoint'] = outputs['cosmosEndpoint']
  ENV['Cosmos__Database'] = outputs['databaseName']
  ENV['Cosmos__Key'] = az_capture('cosmosdb', 'keys', 'list', '--name', outputs['cosmosAccountName'],
    '--resource-group', RESOURCE_GROUP, '--query', 'primaryMasterKey', '--output', 'tsv')
  ENV['AzureWebJobsStorage'] = az_capture('storage', 'account', 'show-connection-string',
    '--name', outputs['storageAccountName'], '--resource-group', RESOURCE_GROUP,
    '--query', 'connectionString', '--output', 'tsv')
  ENV['ProcessingQueueName'] = outputs['queueName']
  ENV['EHCP_TEST_COSMOS_KEY'] = ENV['Cosmos__Key']
  ENV['EHCP_TEST_COSMOS_ENDPOINT'] = ENV['Cosmos__Endpoint']
  warn 'WARNING: remote specs delete all documents in the sandbox email and case containers, scenario by scenario.'
  Dir.glob('tests/Ehcp.Specs/TestResults/*.trx').each { |f| File.delete(f) }
  with_livingdoc_title("Ehcp Specs - remote: #{URI(outputs['apiUrl']).host}") do
    dotnet 'test', 'tests/Ehcp.Specs', '--no-build', *extra_args,
      '--logger', 'trx', '--results-directory', 'tests/Ehcp.Specs/TestResults'
  end
end

# LivingDocGen reads its title from livingdocgen.json at report time. Set it for one run, then restore the file.
def with_livingdoc_title(title)
  original = File.read(LIVINGDOC_CONFIG)
  config = JSON.parse(original)
  config['title'] = title
  File.write(LIVINGDOC_CONFIG, JSON.pretty_generate(config))
  yield
ensure
  File.write(LIVINGDOC_CONFIG, original) if original
end

desc 'Run Reqnroll specs against the deployed Azure sandbox (run rake deploy first)'
task test_remote: :build do
  run_remote_specs('--filter', 'Category!=wip&Category!=todo')
end

desc 'Run only @wip-tagged specs against the deployed Azure sandbox'
task test_remote_wip: :build do
  run_remote_specs('--filter', 'Category=wip')
end
