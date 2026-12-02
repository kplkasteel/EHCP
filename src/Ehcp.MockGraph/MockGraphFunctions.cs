using System.Collections.Concurrent;
using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization;
using Microsoft.Azure.Functions.Worker;
using Microsoft.Azure.Functions.Worker.Http;

namespace Ehcp.MockGraph;

public sealed class MockGraphFunctions
{
    private static readonly JsonSerializerOptions Options = new(JsonSerializerDefaults.Web)
    {
        Converters = { new JsonStringEnumConverter(allowIntegerValues: false) }
    };

    private static readonly ConcurrentDictionary<string, string> Messages = new(StringComparer.Ordinal);

    [Function("SeedGraphMessage")]
    public async Task<HttpResponseData> SeedAsync(
        [HttpTrigger(AuthorizationLevel.Anonymous, "post", Route = "api/seed")] HttpRequestData req)
    {
        string body = await new StreamReader(req.Body).ReadToEndAsync();
        string? id = JsonNode.Parse(body)?["id"]?.GetValue<string>();
        if (id is null) return req.CreateResponse(HttpStatusCode.BadRequest);
        Messages[id] = body;
        return req.CreateResponse(HttpStatusCode.NoContent);
    }

    [Function("GetGraphMessage")]
    public async Task<HttpResponseData> GetMessageAsync(
        [HttpTrigger(AuthorizationLevel.Anonymous, "get", Route = "v1.0/users/{user}/messages/{id}")] HttpRequestData req,
        string user, string id)
    {
        if (!Messages.TryGetValue(id, out string? messageJson))
            return req.CreateResponse(HttpStatusCode.NotFound);
        HttpResponseData response = req.CreateResponse(HttpStatusCode.OK);
        response.Headers.Add("Content-Type", "application/json");
        await response.WriteStringAsync(messageJson);
        return response;
    }
}