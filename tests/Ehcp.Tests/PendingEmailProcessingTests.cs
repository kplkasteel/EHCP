using Ehcp.Application;
using Ehcp.Core;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Ehcp.Tests;

public sealed class PendingEmailProcessingTests
{
    private const string Mailbox = "mailbox-one";
    private static readonly DateTimeOffset Received = new(2026, 11, 1, 9, 0, 0, TimeSpan.Zero);
    private static readonly DateOnly Dob = new(2016, 6, 18);
    private static readonly Relationship Parent = new("parent", "Helen Lindley", "helen@example.com", null, ConfidenceBand.Low);

    [Theory]
    [InlineData("Rosa Lindley", null, true, false, ChildStatus.Folded, null)]
    [InlineData("Rosa", null, true, false, ChildStatus.Folded, null)]
    [InlineData(null, "999 222 1113", false, false, ChildStatus.Folded, null)]
    [InlineData("Rosa Lindley", null, false, true, ChildStatus.Folded, null)]
    [InlineData("Rosa Lindley", null, false, false, ChildStatus.PendingMatch, 5d)]
    [InlineData(null, null, true, false, ChildStatus.PendingMatch, 7d)]
    public async Task NewCaseReassessesPendingChildrenUsingExistingEvidenceRules(
        string? name, string? nhs, bool hasDob, bool hasParent, ChildStatus status, double? score)
    {
        var fixture = new Fixture();
        ChildResult original = Pending(name, nhs, hasDob ? Dob : null, hasParent ? [Parent] : []);
        fixture.Emails.Seed(Email("pending", [original]));
        fixture.Lookup.Ids = ["pending"];

        await fixture.ProcessAsync();

        ChildResult actual = Assert.Single(fixture.Emails.Get("pending").Children);
        Assert.Equal(status, actual.Status);
        CaseDocument created = Assert.Single(fixture.Cases.Documents);
        Assert.Equal(status == ChildStatus.Folded ? created.EntityId : null, actual.MatchedCaseId);
        if (score is null)
            Assert.Empty(actual.PossibleCaseMatches);
        else
        {
            PossibleCaseMatch match = Assert.Single(actual.PossibleCaseMatches);
            Assert.Equal(created.EntityId, match.EntityId);
            Assert.Equal(ConfidenceBand.Low, match.ConfidenceBand);
            Assert.Equal(score, match.Score);
        }
        Assert.Equal("trigger", fixture.Lookup.TriggeringEmailId);
        Assert.Equal(Mailbox, fixture.Lookup.MailboxId);
        Assert.Equal("999 222 1113", fixture.Lookup.Target!.NhsNumber);
        Assert.Contains(fixture.Lookup.Target.Relationships, item => item.Name == "Helen Lindley");
    }

    [Theory]
    [InlineData(-30)]
    [InlineData(30)]
    public async Task FoldPreservesFactHistoryAndUsesStoredCommunicationMetadata(int days)
    {
        var fixture = new Fixture();
        ChildResult child = Pending("Rosa Lindley", dob: Dob) with
        {
            PossibleCaseMatches = [new("unrelated", ConfidenceBand.Low, 3)],
            Attributes = [new("school", "Hillside Academy", ConfidenceBand.High)]
        };
        EmailDocument pending = Email("pending", [child]) with { ReceivedDateTime = Received.AddDays(days) };
        fixture.Emails.Seed(pending);
        fixture.Lookup.Ids = [pending.Id];

        await fixture.ProcessAsync();

        ChildResult folded = Assert.Single(fixture.Emails.Get(pending.Id).Children);
        Assert.Equal(ChildStatus.Folded, folded.Status);
        Assert.Empty(folded.PossibleCaseMatches);
        CaseDocument created = Assert.Single(fixture.Cases.Documents);
        Assert.Collection(created.Attributes,
            item => { Assert.Equal("Oakfield Primary", item.Value); Assert.Equal("trigger", item.SourceEmailId); },
            item => { Assert.Equal("Hillside Academy", item.Value); Assert.Equal(pending.Id, item.SourceEmailId); });
        Assert.Equal(days > 0 ? pending.Id : "trigger", created.Communications[0].EmailId);
        Communication communication = Assert.Single(created.Communications, item => item.EmailId == pending.Id);
        Assert.Equal(pending.ReceivedDateTime, communication.ReceivedDateTime);
        Assert.Null(communication.Subject);
        Assert.Null(communication.Summary);
        Assert.Equal(-1, DocumentRules.EmailTtl(fixture.Emails.Get(pending.Id)));
    }

    [Fact]
    public async Task OnlyPendingChildrenChangeAndOtherCasesRemainUntouched()
    {
        var fixture = new Fixture();
        CaseDocument unrelated = Case("other", "Owen Price", "other-nhs", new DateOnly(2012, 10, 10));
        fixture.Cases.Seed(unrelated);
        ChildResult other = Pending("Kit Dale", dob: new DateOnly(2011, 3, 3));
        ChildResult folded = Pending("Rosa Lindley", dob: Dob) with { Status = ChildStatus.Folded, MatchedCaseId = "other" };
        ChildResult conflict = Pending("Rosa Lindley", dob: Dob) with
        {
            Status = ChildStatus.Conflict,
            PossibleCaseMatches = [new("other", ConfidenceBand.Low, 3)]
        };
        fixture.Emails.Seed(Email("pending", [other, Pending("Rosa Lindley", dob: Dob), folded, conflict]));
        EmailDocument discarded = Email("discarded", []) with { Status = EmailProcessingStatus.Discarded, Rationale = "Not relevant" };
        fixture.Emails.Seed(discarded);
        fixture.Lookup.Ids = ["pending", "discarded"];

        await fixture.ProcessAsync();

        IReadOnlyList<ChildResult> children = fixture.Emails.Get("pending").Children;
        Assert.Equal(other, children[0]);
        Assert.Equal(ChildStatus.Folded, children[1].Status);
        Assert.Equal(folded, children[2]);
        Assert.Equal(conflict, children[3]);
        Assert.Equal(discarded, fixture.Emails.Get("discarded"));
        Assert.Equal(unrelated, fixture.Cases.Get("other"));
    }

    [Theory]
    [InlineData("empty", EmailProcessingStatus.Discarded)]
    [InlineData("irrelevant", EmailProcessingStatus.Discarded)]
    [InlineData("insufficient", EmailProcessingStatus.Processed)]
    public async Task NoCaseCreationMeansNoPendingLookup(string input, EmailProcessingStatus status)
    {
        var fixture = new Fixture();
        fixture.Extraction.Value = input switch
        {
            "empty" => new EmailExtraction([]),
            "irrelevant" => new EmailExtraction([fixture.TriggerChild], Relevance: false, Rationale: "Not relevant"),
            _ => new EmailExtraction([new ExtractedChild(null, null, null, null, [], [])])
        };

        await fixture.ProcessAsync();

        Assert.Equal(status, fixture.Emails.Get("trigger").Status);
        Assert.Empty(fixture.Cases.Documents);
        Assert.Equal(0, fixture.Lookup.Calls);
    }

    [Fact]
    public async Task FoldingIntoAnExistingCaseDoesNotTriggerReassessment()
    {
        var fixture = new Fixture();
        fixture.Cases.Seed(Case("existing", "Rosa Lindley", "999 222 1113", Dob));

        await fixture.ProcessAsync();

        Assert.Equal("existing", Assert.Single(fixture.Emails.Get("trigger").Children).MatchedCaseId);
        Assert.Equal(0, fixture.Lookup.Calls);
        Assert.Single(fixture.Cases.Documents);
    }

    [Fact]
    public async Task RetryResumesReassessmentAfterCaseCreationAndLookupFailure()
    {
        var fixture = new Fixture();
        fixture.Emails.Seed(Email("pending", [Pending("Rosa Lindley", dob: Dob)]));
        fixture.Lookup.Ids = ["pending"];
        fixture.Lookup.FailNext = true;

        await Assert.ThrowsAsync<DocumentStoreException>(() => fixture.ProcessAsync());
        Assert.Equal(EmailProcessingStatus.Failed, fixture.Emails.Get("trigger").Status);
        string createdId = Assert.Single(fixture.Cases.Documents).EntityId;

        await fixture.ProcessAsync();

        Assert.Equal(EmailProcessingStatus.Processed, fixture.Emails.Get("trigger").Status);
        Assert.Equal(createdId, Assert.Single(fixture.Emails.Get("pending").Children).MatchedCaseId);
        Assert.Single(fixture.Cases.Documents);
        Assert.Equal(2, fixture.Lookup.Calls);
        Assert.Equal(2, fixture.Cases.Get(createdId).Communications.Count);
        await fixture.ProcessAsync();
        Assert.Equal(2, fixture.Lookup.Calls);
    }

    [Fact]
    public async Task RetryAfterPendingEmailWriteFailureDoesNotDuplicateCaseFacts()
    {
        var fixture = new Fixture();
        fixture.Emails.Seed(Email("pending", [Pending("Rosa Lindley", dob: Dob) with
        {
            Attributes = [new("address", "9 Mill Street", ConfidenceBand.High)]
        }]));
        fixture.Lookup.Ids = ["pending"];
        fixture.Emails.BeforeReplace = id =>
        {
            if (id != "pending") return;
            fixture.Emails.BeforeReplace = null;
            throw new DocumentStoreException(StoreFailure.Unavailable);
        };

        await Assert.ThrowsAsync<DocumentStoreException>(() => fixture.ProcessAsync());
        await fixture.ProcessAsync();

        CaseDocument created = Assert.Single(fixture.Cases.Documents);
        Assert.Equal(2, created.Communications.Count);
        Assert.Single(created.Attributes, item => item.Type == "address" && item.SourceEmailId == "pending");
        Assert.Equal(ChildStatus.Folded, Assert.Single(fixture.Emails.Get("pending").Children).Status);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task StaleEtagsReloadAndConvergeWithoutDuplicateCommunications(bool caseWrite)
    {
        var fixture = new Fixture();
        fixture.Emails.Seed(Email("pending", [Pending("Rosa Lindley", dob: Dob)]));
        fixture.Lookup.Ids = ["pending"];
        bool injected = false;
        Action<string> conflict = id =>
        {
            if (injected || (caseWrite ? fixture.Lookup.Calls == 0 : id != "pending")) return;
            injected = true;
            throw new DocumentStoreException(StoreFailure.PreconditionFailed);
        };
        if (caseWrite) fixture.Cases.BeforeReplace = conflict;
        else fixture.Emails.BeforeReplace = conflict;

        await fixture.ProcessAsync();

        Assert.True(injected);
        Assert.Equal(ChildStatus.Folded, Assert.Single(fixture.Emails.Get("pending").Children).Status);
        Assert.Equal(2, Assert.Single(fixture.Cases.Documents).Communications.Count);
    }

    [Fact]
    public async Task NullExtractionChildIsRejectedBeforeAnyCaseWrite()
    {
        var fixture = new Fixture();
        fixture.Extraction.Value = new EmailExtraction([null!]);

        await Assert.ThrowsAsync<DocumentValidationException>(() => fixture.ProcessAsync());

        Assert.Empty(fixture.Cases.Documents);
        Assert.Equal(EmailProcessingStatus.Failed, fixture.Emails.Get("trigger").Status);
        Assert.Equal(0, fixture.Lookup.Calls);
    }

    [Fact]
    public async Task AlreadyCancelledMessageDoesNotWriteDocumentsOrRunLookup()
    {
        var fixture = new Fixture();
        using var cancellation = new CancellationTokenSource();
        cancellation.Cancel();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => fixture.ProcessAsync(cancellation.Token));

        Assert.Empty(fixture.Emails.Documents);
        Assert.Empty(fixture.Cases.Documents);
        Assert.Equal(0, fixture.Lookup.Calls);
    }

    [Fact]
    public async Task InvalidStoredChildIsReportedAsValidationFailure()
    {
        var fixture = new Fixture();
        fixture.Emails.Seed(Email("pending", [null!]));
        fixture.Lookup.Ids = ["pending"];

        await Assert.ThrowsAsync<DocumentValidationException>(() => fixture.ProcessAsync());

        Assert.Equal(EmailProcessingStatus.Failed, fixture.Emails.Get("trigger").Status);
        Assert.Null(Assert.Single(fixture.Emails.Get("pending").Children));
    }

    [Fact]
    public async Task ExhaustedEtagsSurfaceFailureAfterFiveAttempts()
    {
        var fixture = new Fixture();
        fixture.Emails.Seed(Email("pending", [Pending("Rosa Lindley", dob: Dob)]));
        fixture.Lookup.Ids = ["pending"];
        int attempts = 0;
        fixture.Emails.BeforeReplace = id =>
        {
            if (id != "pending") return;
            attempts++;
            throw new DocumentStoreException(StoreFailure.PreconditionFailed);
        };

        DocumentStoreException error = await Assert.ThrowsAsync<DocumentStoreException>(() => fixture.ProcessAsync());

        Assert.Equal(StoreFailure.PreconditionFailed, error.Failure);
        Assert.Equal(5, attempts);
        Assert.Equal(EmailProcessingStatus.Failed, fixture.Emails.Get("trigger").Status);
        Assert.Equal(ChildStatus.PendingMatch, Assert.Single(fixture.Emails.Get("pending").Children).Status);
        Assert.Equal(2, Assert.Single(fixture.Cases.Documents).Communications.Count);
    }

    [Fact]
    public async Task ReloadPreservesAChildResolvedByAnotherWorker()
    {
        var fixture = new Fixture();
        EmailDocument pending = Email("pending", [Pending("Rosa Lindley", dob: Dob)]);
        fixture.Emails.Seed(pending);
        fixture.Lookup.Ids = ["pending"];
        fixture.Emails.BeforeReplace = id =>
        {
            if (id != "pending") return;
            fixture.Emails.BeforeReplace = null;
            fixture.Emails.Seed(pending with
            {
                Children = [pending.Children[0] with { Status = ChildStatus.Folded, MatchedCaseId = "other-case" }]
            });
            throw new DocumentStoreException(StoreFailure.PreconditionFailed);
        };

        await fixture.ProcessAsync();

        ChildResult child = Assert.Single(fixture.Emails.Get("pending").Children);
        Assert.Equal(ChildStatus.Folded, child.Status);
        Assert.Equal("other-case", child.MatchedCaseId);
    }

    [Fact]
    public async Task ContradictoryHistoricalEvidenceIsNotFoldedOrFlaggedAutomatically()
    {
        var fixture = new Fixture();
        ChildResult contradictory = Pending("Rosa Lindley", "different-nhs", Dob);
        fixture.Emails.Seed(Email("pending", [contradictory]));
        fixture.Lookup.Ids = ["pending"];

        await fixture.ProcessAsync();

        Assert.Equal(contradictory, Assert.Single(fixture.Emails.Get("pending").Children));
        CaseDocument created = Assert.Single(fixture.Cases.Documents);
        Assert.Single(created.Communications);
        Assert.Empty(created.Conflicts);
    }

    private static ChildResult Pending(string? name, string? nhs = null, DateOnly? dob = null, IReadOnlyList<Relationship>? parents = null) =>
        new(name, ChildStatus.PendingMatch, nhs, null, dob, null, [], parents ?? [], []);

    private static EmailDocument Email(string id, IReadOnlyList<ChildResult> children) =>
        new(id, "unrelated-thread", Direction.inbound, Received.AddDays(-30), children, EmailProcessingStatus.Processed);

    private static CaseDocument Case(string id, string name, string nhs, DateOnly dob) =>
        new(id, id, name, null, nhs, dob, [], [], [], []);

    private sealed class Fixture
    {
        public MemoryStore<EmailDocument> Emails { get; } = new(item => item.Id);
        public MemoryStore<CaseDocument> Cases { get; } = new(item => item.EntityId);
        public PendingLookup Lookup { get; } = new();
        public Extraction Extraction { get; } = new();
        public ExtractedChild TriggerChild { get; } = new("Rosa Lindley", "999 222 1113", null, Dob,
            [Parent], [new("school", "Oakfield Primary", ConfidenceBand.High)]);

        public Fixture() => Extraction.Value = new EmailExtraction([TriggerChild]);

        public async Task ProcessAsync(CancellationToken ct = default)
        {
            var services = new ServiceCollection();
            services.AddLogging();
            services.AddEhcpProcessing();
            services.AddSingleton<IDocumentStore<EmailDocument>>(Emails);
            services.AddSingleton<IDocumentStore<CaseDocument>>(Cases);
            services.AddSingleton<ICaseLookup>(new CaseLookup(Cases));
            services.AddSingleton<IPendingEmailLookup>(Lookup);
            services.AddSingleton<IGraphAPIService>(new Graph());
            services.AddSingleton<IEmailEntityExtractionService>(Extraction);
            await using ServiceProvider provider = services.BuildServiceProvider();
            await provider.GetRequiredService<IEmailProcessor>().ProcessAsync(new(Mailbox, "trigger", "graph-id"), ct);
        }
    }

    private sealed class Graph : IGraphAPIService
    {
        public Task<GraphEmail> GetEmailAsync(string mailboxId, string graphMessageId, CancellationToken ct) =>
            Task.FromResult(new GraphEmail(graphMessageId, "trigger-thread", Direction.inbound, Received, "Trigger subject", "Body"));
    }

    private sealed class Extraction : IEmailEntityExtractionService
    {
        public EmailExtraction Value { get; set; } = new([]);
        public Task<EmailExtraction> ExtractAsync(string mailboxId, GraphEmail email, CancellationToken ct) => Task.FromResult(Value);
    }

    private sealed class PendingLookup : IPendingEmailLookup
    {
        public string[] Ids { get; set; } = [];
        public int Calls { get; private set; }
        public bool FailNext { get; set; }
        public CaseDocument? Target { get; private set; }
        public string? MailboxId { get; private set; }
        public string? TriggeringEmailId { get; private set; }

        public async IAsyncEnumerable<string> FindCandidatesAsync(string mailboxId, CaseDocument createdCase,
            string triggeringEmailId, [System.Runtime.CompilerServices.EnumeratorCancellation] CancellationToken ct)
        {
            Calls++;
            Target = createdCase;
            MailboxId = mailboxId;
            TriggeringEmailId = triggeringEmailId;
            if (FailNext)
            {
                FailNext = false;
                throw new DocumentStoreException(StoreFailure.Unavailable);
            }
            await Task.CompletedTask;
            foreach (string id in Ids) yield return id;
        }
    }

    private sealed class CaseLookup(MemoryStore<CaseDocument> store) : ICaseLookup
    {
        public Task<IReadOnlyList<CaseDocument>> FindCandidatesAsync(string mailboxId, ExtractedChild child, CancellationToken ct) =>
            Task.FromResult<IReadOnlyList<CaseDocument>>(store.Documents.Where(item =>
                (child.NhsNumber is not null && item.NhsNumber == child.NhsNumber)
                || (child.Name == item.Name && child.DateOfBirth is not null && child.DateOfBirth == item.DateOfBirth)).ToArray());

        public Task<IReadOnlyList<CaseDocument>> FindDateOfBirthCandidatesAsync(string mailboxId, DateOnly dob, CancellationToken ct) =>
            Task.FromResult<IReadOnlyList<CaseDocument>>(store.Documents.Where(item => item.DateOfBirth == dob).ToArray());

        public Task<IReadOnlyList<CaseDocument>> FindNameCandidatesAsync(string mailboxId, string name, CancellationToken ct) =>
            Task.FromResult<IReadOnlyList<CaseDocument>>(store.Documents.Where(item => item.Name == name).ToArray());
    }

    private sealed class MemoryStore<T>(Func<T, string> id) : IDocumentStore<T> where T : class
    {
        private readonly Dictionary<string, StoredDocument<T>> documents = [];
        private int version;
        public IEnumerable<T> Documents => documents.Values.Select(item => item.Document);
        public Action<string>? BeforeReplace { get; set; }
        public T Get(string key) => documents[key].Document;
        public void Seed(T item) => documents[id(item)] = new(item, (++version).ToString());

        public Task<StoredDocument<T>> ReadAsync(string mailboxId, string key, CancellationToken ct) =>
            Task.FromResult(documents.TryGetValue(key, out StoredDocument<T>? value)
                ? value : throw new DocumentStoreException(StoreFailure.NotFound));

        public Task<StoredDocument<T>> CreateAsync(string mailboxId, T item, CancellationToken ct)
        {
            if (documents.ContainsKey(id(item))) throw new DocumentStoreException(StoreFailure.Conflict);
            Seed(item);
            return Task.FromResult(documents[id(item)]);
        }

        public Task<StoredDocument<T>> ReplaceAsync(string mailboxId, string key, T item, string etag, CancellationToken ct)
        {
            BeforeReplace?.Invoke(key);
            if (documents[key].ETag != etag) throw new DocumentStoreException(StoreFailure.PreconditionFailed);
            Seed(item);
            return Task.FromResult(documents[key]);
        }

        public Task DeleteAsync(string mailboxId, string key, string etag, CancellationToken ct) =>
            throw new NotSupportedException("These processing tests do not delete records.");
    }
}