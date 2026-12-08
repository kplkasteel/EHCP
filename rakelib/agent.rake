# Extraction agent tasks: publish agents/extraction (instructions and structured output schema) as a new Foundry agent version.

AGENT_DIR = 'agents/extraction'.freeze
AGENT_INSTRUCTIONS = File.join(AGENT_DIR, 'instructions.md').freeze
AGENT_SCHEMA = File.join(AGENT_DIR, 'response-schema.json').freeze
# Read at call time: the :env task fills in the default after this file loads.
def foundry_project_endpoint
  ENV.fetch('Processing__Extraction__Foundry__ProjectEndpoint', '')
end
FOUNDRY_AGENT_NAME = ENV.fetch('Processing__Extraction__Foundry__AgentName', 'ehcp-test-agent-gpt').freeze
FOUNDRY_MODEL = ENV.fetch('FOUNDRY_AGENT_MODEL', 'gpt-4.1-mini').freeze

namespace :agent do
  desc 'Create a new version of the Foundry extraction agent from agents/extraction (instructions + structured output schema)'
  task deploy: :env do
    endpoint = foundry_project_endpoint
    abort 'Set Processing__Extraction__Foundry__ProjectEndpoint to your Foundry project endpoint.' if endpoint.empty?
    token = `az account get-access-token --resource https://ai.azure.com --query accessToken -o tsv 2>#{File::NULL}`.strip
    abort 'Sign in with `az login` before deploying the agent.' if token.empty?

    definition = {
      kind: 'prompt',
      model: FOUNDRY_MODEL,
      temperature: 0,
      instructions: File.read(AGENT_INSTRUCTIONS),
      text: {
        format: { type: 'json_schema', name: 'email_extraction', strict: true, schema: JSON.parse(File.read(AGENT_SCHEMA)) }
      }
    }
    uri = URI("#{endpoint}/agents/#{FOUNDRY_AGENT_NAME}/versions?api-version=v1")
    request = Net::HTTP::Post.new(uri, 'Authorization' => "Bearer #{token}", 'Content-Type' => 'application/json')
    request.body = JSON.generate({ definition: definition })
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 300) { |http| http.request(request) }
    abort "Agent deploy failed (#{response.code}): #{response.body}" unless response.is_a?(Net::HTTPSuccess)
    created = JSON.parse(response.body)
    puts "Deployed #{FOUNDRY_AGENT_NAME} version #{created['version'] || created['id']}."
  end
end
