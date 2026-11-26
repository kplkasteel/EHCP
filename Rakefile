require 'fileutils'
require 'json'
require 'net/http'
require 'rbconfig'
require 'socket'
require 'tmpdir'

SOLUTION = 'Ehcp.slnx'
# Public Cosmos emulator key (same default as CosmosSettings); override with Cosmos__Key.
EMULATOR_KEY = 'C2y6yDjf5/R+ob0N8A7Cgv30VRDJIWEHLM+4QDU5DE2nQ9nDuVTqobD4b8mGGyPMbIZnqyMsEcaGQy67XIw/Jw=='.freeze
BASE_URL = ENV.fetch('Ehcp__BaseUrl', 'http://localhost:5100')
API_DIR = 'src/Ehcp.ApiFunctions'
PROCESSING_DIR = 'src/Ehcp.Processing'
MOCK_GRAPH_DIR = 'src/Ehcp.MockGraph'
MOCK_EXTRACTION_DIR = 'src/Ehcp.MockExtraction'
MOCK_GRAPH_PORT = 7101
MOCK_EXTRACTION_PORT = 7102
MOCK_GRAPH_URL = "http://localhost:#{MOCK_GRAPH_PORT}".freeze
MOCK_EXTRACTION_URL = "http://localhost:#{MOCK_EXTRACTION_PORT}".freeze
# Placeholder Graph identity; the mock Graph service ignores the credentials and tenant.
MOCK_GRAPH_ID = '00000000-0000-0000-0000-000000000000'.freeze
LIVINGDOC_CONFIG = 'tests/Ehcp.Specs/livingdocgen.json'

def dotnet(*args)
  sh 'dotnet', *args
end

# Azure Pipelines sets TF_BUILD=True on every agent. Local runs leave it unset.
def pipeline_run?
  ENV['TF_BUILD'].to_s.casecmp?('true')
end

# Print output as it happens in the pipeline. Ruby buffers stdout when it's piped, which hides build lines.
$stdout.sync = true if pipeline_run?

# Tells the pipeline that a stage has started. Nothing is printed locally.
def vso_set(name)
  puts "##vso[task.setvariable variable=#{name}]true" if pipeline_run?
end

# Azure sandbox. Must already exist; override with EHCP_RESOURCE_GROUP.
RESOURCE_GROUP = ENV.fetch('EHCP_RESOURCE_GROUP', 'jamie-lupton-sandbox-rg')
AZ_DEPLOYMENT = 'ehcp'
# Publish output and zips kept after each deploy, for manual config-zip runs.
DEPLOY_ARTIFACTS = 'artifacts/deploy'
# Function App output name => project. Each app is deployed separately.
AZURE_APPS = {
  'processingAppName' => 'src/Ehcp.Processing',
  'apiAppName' => 'src/Ehcp.ApiFunctions',
  'mockGraphAppName' => 'src/Ehcp.MockGraph',
  'mockExtractionAppName' => 'src/Ehcp.MockExtraction'
}.freeze
def stop_process(pid)
  if Gem.win_platform?
    system('taskkill', '/T', '/F', '/PID', pid.to_s, out: File::NULL, err: File::NULL)
  else
    Process.kill('TERM', pid)
  end
  Process.wait(pid)
rescue Errno::ESRCH, Errno::ECHILD
  nil
end
task default: :go
