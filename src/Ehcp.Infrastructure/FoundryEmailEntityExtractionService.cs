using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using Ehcp.Core;

namespace Ehcp.Infrastructure;

// Calls the Azure AI Foundry agent through the Responses API. Instructions and the structured output
// schema are deployed with the agent (agents/extraction), so the request carries only the email.
public sealed class FoundryEmailEntityExtractionService(HttpClient http, FoundrySettings settings)
    : IEmailEntityExtractionService
{
    private const int MaxErrorLength = 500;

    // Unknown properties fail the call, so output that strays from the schema is rejected.
    private static readonly JsonSerializerOptions StrictOptions = new(CosmosDocumentStore<EmailDocument>.JsonOptions)
    {
        UnmappedMemberHandling = JsonUnmappedMemberHandling.Disallow
    };

    public async Task<EmailExtraction> ExtractAsync(string mailboxId, GraphEmail email, CancellationToken ct)
    {
        var body = new
        {
            input = JsonSerializer.Serialize(new { mailboxId, email }, CosmosDocumentStore<EmailDocument>.JsonOptions),
            agent_reference = new { type = "agent_reference", name = settings.AgentName }
        };

        using var request = new HttpRequestMessage(HttpMethod.Post, $"{settings.ProjectEndpoint.TrimEnd('/')}/openai/v1/responses")
        {
            Content = JsonContent.Create(body)
        };
        request.Headers.Add("api-key", settings.ApiKey);
        using HttpResponseMessage response = await http.SendAsync(request, ct);
        if (!response.IsSuccessStatusCode)
        {
            string error = await response.Content.ReadAsStringAsync(ct);
            throw new HttpRequestException(
                $"Foundry extraction failed with {(int)response.StatusCode}: {Truncate(error, MaxErrorLength)}",
                null,
                response.StatusCode);
        }

        AgentResponse result = await response.Content.ReadFromJsonAsync<AgentResponse>(ct)
                               ?? throw new DocumentValidationException("Foundry extraction response is empty.");
        return ParseExtraction(result);
    }

    private static EmailExtraction ParseExtraction(AgentResponse response)
    {
        if (response.Status != "completed")
            throw new InvalidOperationException($"Foundry extraction did not complete. Status: {response.Status}.");

        string text = response.Output
                          .Where(item => item.Type == "message")
                          .SelectMany(item => item.Content)
                          .FirstOrDefault(content => content.Type == "output_text")?.Text
                      ?? throw new DocumentValidationException("Foundry extraction response has no output text.");
        return JsonSerializer.Deserialize<EmailExtraction>(text, StrictOptions)
               ?? throw new DocumentValidationException("Foundry extraction output is empty.");
    }

    private static string Truncate(string value, int max) => value.Length <= max ? value : value[..max];

    private sealed record AgentResponse(string Status, IReadOnlyList<AgentOutputItem> Output);
    private sealed record AgentOutputItem(string Type, IReadOnlyList<AgentContent> Content);
    private sealed record AgentContent(string Type, string? Text);
}
