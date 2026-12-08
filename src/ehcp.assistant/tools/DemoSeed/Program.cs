// Local frontend test-harness utility. Not part of the backend solution or deployment.
using System.Net.Http.Json;
using System.Text.Json;
using Azure.Storage.Queues;
using Azure.Storage.Queues.Models;
using Ehcp.Core;
using Ehcp.Infrastructure;
using Microsoft.Azure.Cosmos;

const string mailbox = "ehcp-team-shared-1";
var json = CosmosDocumentStore<EmailDocument>.JsonOptions;
using var input = JsonDocument.Parse(await Console.In.ReadToEndAsync());
var fixture = input.RootElement;
var email = fixture.GetProperty("email").Deserialize<EmailDocument>(json)
    ?? throw new InvalidOperationException("Missing email fixture.");
var message = fixture.GetProperty("message").Deserialize<ProcessEmailMessage>(json)
    ?? throw new InvalidOperationException("Missing queue fixture.");
DocumentRules.Validate(email);
if (email.Status != EmailProcessingStatus.Unprocessed || message.MailboxId != mailbox ||
    message.EmailId != email.Id || message.GraphMessageId != email.Id ||
    fixture.GetProperty("graph").GetProperty("id").GetString() != message.GraphMessageId)
    throw new InvalidOperationException("Fixture identifiers or status do not match.");

var settings = new CosmosSettings();
settings.Mailboxes[mailbox] = new MailboxSettings
{
    EmailsContainer = "ehcp-team-emails",
    CasesContainer = "ehcp-team-cases"
};
using var cosmos = new CosmosClient(settings.Endpoint, settings.Key, new CosmosClientOptions
{
    ConnectionMode = ConnectionMode.Gateway,
    UseSystemTextJsonSerializerWithOptions = json
});
var emails = new CosmosDocumentStore<EmailDocument>(cosmos, settings);
var cases = new CosmosDocumentStore<CaseDocument>(cosmos, settings);
using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(60));
var ct = timeout.Token;

// Same store and input setup as GetEmailSteps.Processing.cs; never overwrite existing records.
try
{
    var existing = await emails.ReadAsync(mailbox, email.Id, ct);
    if (existing.Document.Status != EmailProcessingStatus.Unprocessed) return;
}
catch (DocumentStoreException ex) when (ex.Failure == StoreFailure.NotFound)
{
    try { await emails.CreateAsync(mailbox, email, ct); }
    catch (DocumentStoreException conflict) when (conflict.Failure == StoreFailure.Conflict)
    {
        if ((await emails.ReadAsync(mailbox, email.Id, ct)).Document.Status != EmailProcessingStatus.Unprocessed)
            return;
    }
}
foreach (var value in fixture.GetProperty("cases").EnumerateArray())
{
    var record = value.Deserialize<CaseDocument>(json)!;
    DocumentRules.Validate(record);
    try { await cases.CreateAsync(mailbox, record, ct); }
    catch (DocumentStoreException ex) when (ex.Failure == StoreFailure.Conflict) { }
}
using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
using var graph = await http.PostAsJsonAsync("http://localhost:7101/api/seed", fixture.GetProperty("graph"), json, ct);
graph.EnsureSuccessStatusCode();
var extractionResult = fixture.GetProperty("extraction").Deserialize<EmailExtraction>(json)
    ?? throw new InvalidOperationException("Missing extraction fixture.");
using var extraction = await http.PostAsJsonAsync("http://localhost:7102/api/seed",
    new { mailboxId = mailbox, emailId = message.GraphMessageId, result = extractionResult }, json, ct);
extraction.EnsureSuccessStatusCode();
var queue = new QueueClient("UseDevelopmentStorage=true", "ehcp-processing", new QueueClientOptions { MessageEncoding = QueueMessageEncoding.Base64 });
await queue.CreateIfNotExistsAsync(cancellationToken: ct);
await queue.SendMessageAsync(JsonSerializer.Serialize(message, json), cancellationToken: ct);
Console.WriteLine("Local demo email submitted to existing processing queue.");
