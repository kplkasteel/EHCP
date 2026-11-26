# Deploy tasks: Bicep deployment and Function App publish

def az(*args)
  sh "az #{args.join(' ')}"
end

def az_capture(*args)
  # String form runs through the shell so the Windows az.cmd shim resolves.
  output = IO.popen("az #{args.join(' ')}", err: File::NULL, &:read)
  abort "az #{args.first(2).join(' ')} failed." unless $?.success?
  output.strip
end

def deployment_outputs
  JSON.parse(az_capture('deployment', 'group', 'show', '--resource-group', RESOURCE_GROUP,
    '--name', AZ_DEPLOYMENT, '--query', 'properties.outputs', '--output', 'json')).transform_values { |v| v['value'] }
end
# Packs each Function App with func pack and zip-deploys it. Outputs come from the last Bicep deployment.
def publish_function_apps(outputs, only: nil)
  FileUtils.mkdir_p(DEPLOY_ARTIFACTS)
  # func pack reads the worker runtime from here; there is no local.settings.json in these projects.
  ENV['FUNCTIONS_WORKER_RUNTIME'] = 'dotnet-isolated'
  AZURE_APPS.each do |output, project|
    next if only && !only.include?(output)
    # func pack writes <ProjectName>.zip into the --output folder; move it to a stable name.
    pack_dir = File.join(DEPLOY_ARTIFACTS, output)
    FileUtils.mkdir_p(pack_dir)
    # String form so the Windows func.cmd shim resolves.
    sh "func pack #{project} --output #{pack_dir}"
    zip = File.join(DEPLOY_ARTIFACTS, "#{output}.zip")
    FileUtils.mv(Dir.glob(File.join(pack_dir, '*.zip')).first, zip)
    FileUtils.rm_rf(pack_dir)
    puts "Zip for #{output}: #{File.expand_path(zip)}"
    # Freshly created apps can time out on the SCM endpoint, so retry before failing.
    3.times do |attempt|
      az 'functionapp', 'deployment', 'source', 'config-zip', '--resource-group', RESOURCE_GROUP,
        '--name', outputs[output], '--src', zip, '--output', 'none'
      break
    rescue RuntimeError
      raise if attempt == 2
      puts "Zip deploy to #{outputs[output]} failed; retrying in 30s (attempt #{attempt + 2}/3)."
      sleep 30
    end
  end
end

desc 'Deploy the Azure sandbox into the existing resource group: Bicep infrastructure, then publish the four Function Apps'
task :deploy do
  az 'deployment', 'group', 'create', '--resource-group', RESOURCE_GROUP, '--name', AZ_DEPLOYMENT,
    '--template-file', 'infra/main.bicep', '--output', 'none'
  outputs = deployment_outputs
  publish_function_apps(outputs)
  puts "Deployed. API: #{outputs['apiUrl']}"
end

# Short names accepted by publish_apps; keys are the AZURE_APPS output names.
PUBLISH_APP_NAMES = {
  'processing' => 'processingAppName',
  'api' => 'apiAppName',
  'mock-graph' => 'mockGraphAppName',
  'mock-extraction' => 'mockExtractionAppName'
}.freeze

desc 'Republish Function Apps only. rake "publish_apps[api]" for one; no argument publishes all four. No Bicep.'
task :publish_apps, [:app] do |_, args|
  only = nil
  if args[:app]
    only = [PUBLISH_APP_NAMES.fetch(args[:app]) do
      abort "Unknown app '#{args[:app]}'. Use one of: #{PUBLISH_APP_NAMES.keys.join(', ')}."
    end]
  end
  outputs = deployment_outputs
  publish_function_apps(outputs, only: only)
  puts "Published. API: #{outputs['apiUrl']}"
end
