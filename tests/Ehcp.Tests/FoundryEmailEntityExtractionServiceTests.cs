using System.Net;
using System.Text.Json;
using Ehcp.Core;
using Ehcp.Infrastructure;
using Xunit;

namespace Ehcp.Tests;

public sealed class FoundryEmailEntityExtractionServiceTests
{
    private static readonly GraphEmail Email = new("graph-1", "conversation-1", Direction.inbound,
        new DateTimeOffset(2026, 11, 1, 9, 0, 0, TimeSpan.Zero), "EHCP request", "Please assess my son.");

    [Fact]
    public async Task ReadsOutputTextFromCompletedMessage()
    {
        var service = Create(HttpStatusCode.OK, Response("completed", Text("""{"children":[],"summary":"s","relevance":false,"rationale":"out of office"}""")));

        EmailExtraction extraction = await service.ExtractAsync("mailbox-one", Email, default);

        Assert.False(extraction.Relevance);
        Assert.Empty(extraction.Children);
    }

    [Fact]
    public async Task RejectsIncompleteResponse()
    {
        var service = Create(HttpStatusCode.OK, Response("incomplete", Text("{}")));

        await Assert.ThrowsAsync<InvalidOperationException>(() => service.ExtractAsync("mailbox-one", Email, default));
    }

    [Fact]
    public async Task RejectsOutputWithPropertyOutsideSchema()
    {
        var service = Create(HttpStatusCode.OK, Response("completed", Text("""{"children":[],"unexpected":1}""")));

        await Assert.ThrowsAsync<JsonException>(() => service.ExtractAsync("mailbox-one", Email, default));
    }

    [Fact]
    public async Task RejectsResponseWithoutOutputText()
    {
        var service = Create(HttpStatusCode.OK, """{"status":"completed","output":[]}""");

        await Assert.ThrowsAsync<DocumentValidationException>(() => service.ExtractAsync("mailbox-one", Email, default));
    }

    [Fact]
    public async Task ErrorStatusIsReportedWithTruncatedBody()
    {
        var service = Create(HttpStatusCode.Unauthorized, new string('x', 2000));

        HttpRequestException error = await Assert.ThrowsAsync<HttpRequestException>(
            () => service.ExtractAsync("mailbox-one", Email, default));

        Assert.Equal(HttpStatusCode.Unauthorized, error.StatusCode);
        Assert.Contains("401", error.Message);
        Assert.True(error.Message.Length < 700);
    }

    private static string Text(string text) => JsonSerializer.Serialize(text);

    private static string Response(string status, string textJson) =>
        $$"""{"status":"{{status}}","output":[{"type":"message","content":[{"type":"output_text","text":{{textJson}}}]}]}""";

    [Fact]
    public async Task SendsConfiguredApiKeyInApiKeyHeader()
    {
        var handler = new StubHandler(HttpStatusCode.OK, Response("completed", Text("""{"children":[],"relevance":false}""")));
        var service = Create(handler);

        await service.ExtractAsync("mailbox-one", Email, default);

        Assert.Equal("test-key", handler.Request!.Headers.GetValues("api-key").Single());
        Assert.False(handler.Request.Headers.Contains("Authorization"));
    }

    private static FoundryEmailEntityExtractionService Create(HttpStatusCode status, string body) =>
        Create(new StubHandler(status, body));

    private static FoundryEmailEntityExtractionService Create(StubHandler handler)
    {
        var http = new HttpClient(handler) { BaseAddress = new Uri("https://example.test/") };
        return new FoundryEmailEntityExtractionService(
            http,
            new FoundrySettings { ProjectEndpoint = "https://example.test/api/projects/test", AgentName = "agent", ApiKey = "test-key" });
    }

    private sealed class StubHandler(HttpStatusCode status, string body) : HttpMessageHandler
    {
        public HttpRequestMessage? Request { get; private set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Request = request;
            return Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(body, System.Text.Encoding.UTF8, "application/json") });
        }
    }
}
