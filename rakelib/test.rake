# Test tasks: unit, Specs, Azurite, local services, remote Specs

# Bypass proxy settings for local hosts and require an initialized Functions runtime.
def function_host_ready?(url, functions)
  uri = URI(url)
  host = uri.host == 'localhost' ? '127.0.0.1' : uri.host
  http = Net::HTTP.new(host, uri.port, nil)
  http.open_timeout = 2
  http.read_timeout = 2
  response = http.get('/admin/host/status')
  return false unless response.is_a?(Net::HTTPSuccess) && JSON.parse(response.body)['state'] == 'Running'

  functions.all? do |name|
    status = http.get("/admin/functions/#{name}/status")
    status.is_a?(Net::HTTPSuccess) && Array(JSON.parse(status.body)['errors']).empty?
  end
rescue SystemCallError, IOError, Timeout::Error, JSON::ParserError
  false
end

def wait_for_function_host(pid, name, url, functions, timeout: 90)
  deadline = Time.now + timeout
  until function_host_ready?(url, functions)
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
def function_command(directory, port)
  root = File.expand_path(File.join(directory, 'bin', 'Debug', 'net10.0'))
  root = root.tr('/', '\\') if Gem.win_platform?
  %w[host.json worker.config.json functions.metadata].each do |file|
    abort "Missing #{file} in #{root}. Run rake build first." unless File.file?(File.join(root, file))
  end
  ['func', 'start', '--dotnet-isolated', '--no-build', '--script-root', root, '--port', port.to_s]
end

# Starts the API, Processing host and both mock services. Returns { name => pid }.
def start_services(pids = {})
  hosts = {
    'API' => [API_DIR, URI(BASE_URL).port],
    'Processing' => [PROCESSING_DIR, 7071],
    'MockGraph' => [MOCK_GRAPH_DIR, MOCK_GRAPH_PORT],
    'MockExtraction' => [MOCK_EXTRACTION_DIR, MOCK_EXTRACTION_PORT]
  }
  commands = hosts.transform_values { |directory, port| function_command(directory, port) }
  hosts.each_value do |_, port|
    abort "Port #{port} is already in use. Stop the existing host before running rake up." if port_open?(port)
  end
  commands.each { |name, command| pids[name] = Process.spawn(*command, chdir: command[command.index('--script-root') + 1]) }
  pids
end

def wait_for_services(pids)
  wait_for_function_host(pids['API'], 'API', BASE_URL, %w[GetEmail GetCase])
  wait_for_function_host(pids['MockGraph'], 'MockGraph', MOCK_GRAPH_URL, %w[SeedGraphMessage GetGraphMessage])
  wait_for_function_host(pids['MockExtraction'], 'MockExtraction', MOCK_EXTRACTION_URL, %w[SeedExtraction Extract])
  wait_for_function_host(pids['Processing'], 'Processing', 'http://localhost:7071', %w[ProcessEmail])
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
  command = function_command(API_DIR, URI(BASE_URL).port)
  Dir.chdir(command[command.index('--script-root') + 1]) { sh(*command) }
end

desc 'Run the Processing function host in the foreground'
task processing: :build do
  configure_environment
  command = function_command(PROCESSING_DIR, 7071)
  Dir.chdir(command[command.index('--script-root') + 1]) { sh(*command) }
end

desc 'Start Azurite, API, Processing host, MockGraph and MockExtraction; Ctrl+C stops owned services'
task up: :build do
  pids = {}
  azurite = nil
  begin
    azurite = start_azurite
    # The opt-in UI demo uses a fresh queue. Provision it before the trigger starts.
    # Leave ordinary rake up and rake go unchanged.
    if ENV['ProcessingQueueName'] == 'ehcp-us0012-demo'
      abort 'The UI demo requires local Azurite storage.' unless ENV['AzureWebJobsStorage'] == 'UseDevelopmentStorage=true'
      dotnet 'run', '--project', 'src/ehcp.assistant/tools/DemoSeed/DemoSeed.csproj', '--no-launch-profile', '--', '--ensure-queue'
    end
    start_services(pids)
    wait_for_services(pids)
    puts "Services ready: API #{BASE_URL}, MockGraph #{MOCK_GRAPH_URL}, MockExtraction #{MOCK_EXTRACTION_URL}. Ctrl+C to stop."
    watch_services(pids)
  rescue Interrupt
    nil
  ensure
    stop_services(pids)
    stop_process(azurite) if azurite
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
  dotnet 'test', 'tests/Ehcp.Specs', '--no-build', '--settings', '.runsettings', '--filter', 'Category!=wip&Category!=todo&Category!=integration&Category!=ai_eval',
    '--logger', 'trx', '--results-directory', 'tests/Ehcp.Specs/TestResults'
end

desc 'Run only @wip-tagged Reqnroll specs against already running services (see rake up)'
task wip: [:build, :env] do
  ENV['EHCP_SKIP_HOST_BUILD'] = '1'
  clear_trx_results
  dotnet 'test', 'tests/Ehcp.Specs', '--no-build', '--settings', '.runsettings', '--filter', 'Category=wip',
    '--logger', 'trx', '--results-directory', 'tests/Ehcp.Specs/TestResults'
end

desc 'Run the @integration real AI extraction scenario (queue to storage) against the live Foundry agent'
task integration: [:env] do
  # Sets Foundry for this process and for any host the test hooks start. Hosts already running under `rake up`
  # keep the mode they were started with, so start them with Processing__Extraction__Mode=foundry set.
  ENV['Processing__Extraction__Mode'] = 'foundry'
  abort 'Set Processing__Extraction__Foundry__ProjectEndpoint to your Foundry project endpoint.' if ENV['Processing__Extraction__Foundry__ProjectEndpoint'].to_s.empty?
  abort 'Set Processing__Extraction__Foundry__ApiKey to your Foundry API key.' if ENV['Processing__Extraction__Foundry__ApiKey'].to_s.empty?
  ENV['EHCP_SKIP_HOST_BUILD'] = '1'
  clear_trx_results
  dotnet 'test', 'tests/Ehcp.Specs', '--no-build', '--settings', '.runsettings', '--filter', 'Category=integration',
    '--logger', 'trx', '--results-directory', 'tests/Ehcp.Specs/TestResults'
end

desc 'Run the @ai_eval Foundry accuracy gate against the live Foundry agent'
task ai_eval: [:env] do
  ENV['Processing__Extraction__Mode'] = 'foundry'
  abort 'Set Processing__Extraction__Foundry__ProjectEndpoint to your Foundry project endpoint.' if ENV['Processing__Extraction__Foundry__ProjectEndpoint'].to_s.empty?
  abort 'Set Processing__Extraction__Foundry__ApiKey to your Foundry API key.' if ENV['Processing__Extraction__Foundry__ApiKey'].to_s.empty?
  ENV['EHCP_SKIP_HOST_BUILD'] = '1'
  clear_trx_results
  dotnet 'test', 'tests/Ehcp.Specs', '--no-build', '--settings', '.runsettings', '--filter', 'Category=ai_eval',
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
  run_remote_specs('--filter', 'Category!=wip&Category!=todo&Category!=integration&Category!=ai_eval')
end

desc 'Run only @wip-tagged specs against the deployed Azure sandbox'
task test_remote_wip: :build do
  run_remote_specs('--filter', 'Category=wip')
end
