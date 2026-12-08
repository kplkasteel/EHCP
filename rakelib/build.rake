# Build tasks: restore, build, env

# In the pipeline, runs dotnet and saves its output to log_path. Locally, runs dotnet exactly as before.
def dotnet_logged(args, log_path)
  return dotnet(*args) unless pipeline_run?
  puts "dotnet #{args.join(' ')}"
  FileUtils.mkdir_p(File.dirname(log_path))
  ok = File.open(log_path, 'w') do |log|
    IO.popen(['dotnet', *args], err: [:child, :out]) do |io|
      io.each_line { |line| print line; log.write(line) }
    end
    $?.success?
  end
  abort "dotnet #{args.first} failed (see #{log_path})" unless ok
end
def configure_environment
  {
    'Cosmos__Endpoint' => 'https://localhost:8081',
    'Cosmos__Key' => EMULATOR_KEY,
    'Cosmos__Database' => 'ehcp-team-shared-1',
    'Cosmos__Initialize' => 'true',
    'ASPNETCORE_ENVIRONMENT' => 'Development',
    'DOTNET_ENVIRONMENT' => 'Development',
    'AZURE_FUNCTIONS_ENVIRONMENT' => 'Development',
    'FUNCTIONS_WORKER_RUNTIME' => 'dotnet-isolated',
    'Ehcp__BaseUrl' => BASE_URL,
    'AzureWebJobsStorage' => 'UseDevelopmentStorage=true',
    'ProcessingQueueName' => 'ehcp-processing',
    'Processing__Graph__Mode' => 'Live',
    'Processing__Graph__BaseUrl' => MOCK_GRAPH_URL,
    'Processing__Graph__LoginBaseUrl' => MOCK_GRAPH_URL,
    'Processing__Graph__TenantId' => MOCK_GRAPH_ID,
    'Processing__Graph__ClientId' => MOCK_GRAPH_ID,
    'Processing__Graph__ClientSecret' => 'local-mock-secret',
    'Processing__Graph__Mailboxes__ehcp-team-shared-1' => 'mock-mailbox@localhost',
    'Processing__Extraction__Mode' => 'mock',
    'Processing__Extraction__Endpoint' => "#{MOCK_EXTRACTION_URL}/api/extract",
    'Processing__Extraction__Foundry__ProjectEndpoint' => 'https://jamielupton-8037-resource.services.ai.azure.com/api/projects/jamielupton-8037',
    'MockGraph__BaseUrl' => MOCK_GRAPH_URL,
    'MockExtraction__BaseUrl' => MOCK_EXTRACTION_URL
  }.each { |name, value| ENV[name] ||= value }
  ENV['EHCP_TEST_COSMOS_KEY'] ||= ENV['Cosmos__Key']
  ENV['EHCP_TEST_COSMOS_ENDPOINT'] ||= ENV['Cosmos__Endpoint']
end
desc 'Set environment variables'
task :env do
  configure_environment
end

desc 'Restore packages'
task restore: :env do
  dotnet_logged(['restore', SOLUTION], 'artifacts/build/restore.log')
end

desc 'Build solution'
task build: :restore do
  dotnet_logged(['build', SOLUTION, '--no-restore'], 'artifacts/build/build.log')
end
