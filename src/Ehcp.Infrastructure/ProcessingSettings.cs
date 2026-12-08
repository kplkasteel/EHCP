namespace Ehcp.Infrastructure;

public sealed class GraphSettings
{
    public string BaseUrl { get; set; } = "http://localhost:7101";
    public Dictionary<string, string> Mailboxes { get; set; } = new(StringComparer.Ordinal);
}

public sealed class ExtractionSettings
{
    // mock: local mock extraction service at Endpoint. foundry: Azure AI Foundry agent at Foundry.
    public string Mode { get; set; } = "mock";
    public string Endpoint { get; set; } = "http://localhost:7102/api/extract";
    public FoundrySettings Foundry { get; set; } = new();
}

public sealed class FoundrySettings
{
    public string ProjectEndpoint { get; set; } = "";
    public string AgentName { get; set; } = "ehcp-test-agent-gpt";
    // Supplied by Processing__Extraction__Foundry__ApiKey. Never committed.
    public string ApiKey { get; set; } = "";
}
