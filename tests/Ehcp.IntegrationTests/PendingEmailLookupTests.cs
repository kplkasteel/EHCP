using System.Text.Json;
using System.Text.Json.Nodes;
using Ehcp.Core;
using Ehcp.Infrastructure;
using Microsoft.Azure.Cosmos;
using Xunit;

namespace Ehcp.IntegrationTests;

public sealed class PendingEmailLookupTests
{
    private static readonly DateOnly Dob = new(2016, 6, 18);

    [EmulatorFact]
    public async Task LookupUsesAlternativeNormalizedEvidenceAndOnlyEligibleChildrenInTheSelectedMailbox()
    {
        await using var fixture = new Fixture();
        await fixture.InitializeAsync();
        CaseDocument target = Target() with
        {
            CaseId = "S-123",
            Relationships = [new("parent", "Helen Lindley", "helen@example.com", null, ConfidenceBand.High)],
            Attributes = [new("dfeId", "D-95001", ConfidenceBand.High), new("mosaicId", "M-456", ConfidenceBand.High),
                new("gp", "Dr Shah", ConfidenceBand.High), new("school", "Oakfield", ConfidenceBand.High)]
        };
        var candidates = new Dictionary<string, ChildResult>
        {
            ["name"] = Pending("R. Lindley"),
            ["dob"] = Pending(null) with { DateOfBirth = Dob },
            ["nhs"] = Pending(null) with { NhsNumber = " 999 222 1113 " },
            ["synergy-root"] = Pending(null) with { CaseId = " s-123 " },
            ["synergy-attribute"] = Pending(null) with { Attributes = [new("synergyId", " s-123 ", ConfidenceBand.High)] },
            ["dfe"] = Pending(null) with { Attributes = [new(" DFEID ", " d-95001 ", ConfidenceBand.High)] },
            ["mosaic"] = Pending(null) with { Attributes = [new("mosaicId", " m-456 ", ConfidenceBand.High)] },
            ["parent-name"] = Pending(null) with { Relationships = [new("parent", " helen lindley ", null, null, ConfidenceBand.Low)] },
            ["parent-email"] = Pending(null) with { Relationships = [new("parent", "Someone", " HELEN@EXAMPLE.COM ", null, ConfidenceBand.Low)] },
            ["gp"] = Pending(null) with { Attributes = [new(" GP ", " dr shah ", ConfidenceBand.Low)] }
        };
        foreach (var item in candidates)
            await fixture.Emails.CreateAsync("one", Email(item.Key, [item.Value]), default);

        await fixture.Emails.CreateAsync("one", Email("unrelated", [Pending("Kit Dale")]), default);
        await fixture.Emails.CreateAsync("one", Email("school-only", [Pending(null) with
        {
            Attributes = [new("school", "Oakfield", ConfidenceBand.High)]
        }]), default);
        await fixture.Emails.CreateAsync("one", Email("wrong-child", [Pending("Kit Dale"), Pending("Rosa Lindley") with
        {
            Status = ChildStatus.Folded, MatchedCaseId = "other-case"
        }]), default);
        await fixture.Emails.CreateAsync("one", Email("conflict", [Pending("Rosa Lindley") with { Status = ChildStatus.Conflict }]), default);
        await fixture.Emails.CreateAsync("one", Email("discarded", []) with
        {
            Status = EmailProcessingStatus.Discarded, Rationale = "Not relevant"
        }, default);
        await fixture.Emails.CreateAsync("one", Email("in-flight", [Pending("Rosa Lindley")]) with
        {
            Status = EmailProcessingStatus.Processing
        }, default);
        await fixture.Emails.CreateAsync("one", Email("trigger", [Pending("Rosa Lindley")]), default);
        await fixture.Emails.CreateAsync("two", Email("other-mailbox", [Pending("Rosa Lindley")]), default);

        string[] actual = await FindAsync(fixture, target);

        Assert.Equal(candidates.Keys.Order(StringComparer.Ordinal), actual);
    }

    [EmulatorFact]
    public async Task LookupConsumesEveryPageAndDoesNotExcludeStoredEmailsWithLaterReceivedDates()
    {
        await using var fixture = new Fixture();
        await fixture.InitializeAsync();
        string[] ids = Enumerable.Range(0, 105).Select(index => $"pending-{index:D3}").ToArray();
        foreach (string id in ids)
            await fixture.Emails.CreateAsync("one", Email(id, [Pending(null) with { NhsNumber = "999 222 1113" }]) with
            {
                ReceivedDateTime = new DateTimeOffset(2026, 12, 1, 9, 0, 0, TimeSpan.Zero)
            }, default);

        Assert.Equal(ids, await FindAsync(fixture, Target()));
    }

    [EmulatorFact]
    public async Task CreationProvenanceSurvivesReplacementWithoutChangingPublicJson()
    {
        await using var fixture = new Fixture();
        await fixture.InitializeAsync();
        var cases = new CosmosDocumentStore<CaseDocument>(fixture.Client, fixture.Settings);
        CaseDocument target = Target() with { CreationEmailId = "trigger" };
        StoredDocument<CaseDocument> created = await cases.CreateAsync("one", target, default);
        CaseDocument read = (await cases.ReadAsync("one", target.Id, default)).Document;
        Assert.Equal("trigger", read.CreationEmailId);
        StoredDocument<CaseDocument> updated = await cases.ReplaceAsync("one", target.Id,
            read with { Attributes = [new("address", "9 Mill Street", ConfidenceBand.High)] }, created.ETag, default);
        Assert.Equal("trigger", updated.Document.CreationEmailId);
        Assert.Equal("trigger", (await cases.ReadAsync("one", target.Id, default)).Document.CreationEmailId);
        JsonObject publicJson = JsonSerializer.SerializeToNode(updated.Document, CosmosDocumentStore<EmailDocument>.JsonOptions)!.AsObject();
        Assert.False(publicJson.ContainsKey("creationEmailId"));
        ItemResponse<JsonObject> raw = await fixture.Client.GetContainer(fixture.Settings.Database, "one-cases")
            .ReadItemAsync<JsonObject>(target.Id, new PartitionKey(target.Id));
        Assert.Equal("trigger", raw.Resource["creationEmailId"]!.GetValue<string>());
    }

    private static async Task<string[]> FindAsync(Fixture fixture, CaseDocument target)
    {
        var result = new List<string>();
        await foreach (string id in new CosmosPendingEmailLookup(fixture.Client, fixture.Settings)
            .FindCandidatesAsync("one", target, "trigger", default))
            result.Add(id);
        return result.ToArray();
    }

    private static CaseDocument Target() => new("new-case", "new-case", "Rosa Lindley", null, "999 222 1113", Dob, [], [], [], []);
    private static ChildResult Pending(string? name) => new(name, ChildStatus.PendingMatch, null, null, null, null, [], [], []);
    private static EmailDocument Email(string id, IReadOnlyList<ChildResult> children) =>
        new(id, "different-thread", Direction.inbound, DateTimeOffset.UtcNow, children, EmailProcessingStatus.Processed);

    private sealed class Fixture : IAsyncDisposable
    {
        public CosmosSettings Settings { get; } = new()
        {
            Endpoint = Environment.GetEnvironmentVariable("EHCP_TEST_COSMOS_ENDPOINT") ?? "https://localhost:8081",
            Key = Environment.GetEnvironmentVariable("EHCP_TEST_COSMOS_KEY") ?? new CosmosSettings().Key,
            Database = "ehcp-pending-test-" + Guid.NewGuid().ToString("N"),
            Mailboxes = new Dictionary<string, MailboxSettings>
            {
                ["one"] = new() { EmailsContainer = "one-emails", CasesContainer = "one-cases" },
                ["two"] = new() { EmailsContainer = "two-emails", CasesContainer = "two-cases" }
            }
        };
        public CosmosClient Client { get; }
        public CosmosDocumentStore<EmailDocument> Emails { get; }
        private bool initialized;

        public Fixture()
        {
            Client = new CosmosClient(Settings.Endpoint, Settings.Key, new CosmosClientOptions
            {
                ConnectionMode = ConnectionMode.Gateway,
                UseSystemTextJsonSerializerWithOptions = CosmosDocumentStore<EmailDocument>.JsonOptions
            });
            Emails = new(Client, Settings);
        }

        public async Task InitializeAsync()
        {
            await CosmosInitializer.InitializeAsync(Client, Settings);
            initialized = true;
        }

        public async ValueTask DisposeAsync()
        {
            try { if (initialized) await Client.GetDatabase(Settings.Database).DeleteAsync(); }
            finally { Client.Dispose(); }
        }
    }
}