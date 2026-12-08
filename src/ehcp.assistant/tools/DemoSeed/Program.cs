// Local frontend test-harness utility. Not part of the backend solution or deployment.
using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Azure.Storage.Queues;
using Azure.Storage.Queues.Models;
using Ehcp.Core;
using Ehcp.Infrastructure;
using Microsoft.Azure.Cosmos;

const string mailbox = "ehcp-team-shared-1";
const string database = "ehcp-us0012-demo";
var queue = new QueueClient("UseDevelopmentStorage=true", "ehcp-us0012-demo", new QueueClientOptions { MessageEncoding = QueueMessageEncoding.Base64 });
if (args is ["--ensure-queue"])
{
    await queue.CreateIfNotExistsAsync();
    Console.WriteLine("Local demo queue ready: ehcp-us0012-demo");
    return;
}
var json = CosmosDocumentStore<CaseDocument>.JsonOptions;
using var input = JsonDocument.Parse(await Console.In.ReadToEndAsync());
var fixture = input.RootElement;
string emailId = fixture.GetProperty("emailId").GetString()!;
DocumentRules.ValidateId(emailId);
var settings = new CosmosSettings();
using var cosmos = new CosmosClient(settings.Endpoint, settings.Key, new CosmosClientOptions
{
    ConnectionMode = ConnectionMode.Gateway,
    UseSystemTextJsonSerializerWithOptions = json
});
var emails = cosmos.GetContainer(database, "ehcp-team-emails");
var cases = cosmos.GetContainer(database, "ehcp-team-cases");
// Never overwrite a case or processed email. The database must be created by rake up.
try
{
    var existing = await emails.ReadItemAsync<EmailDocument>(emailId, new PartitionKey(emailId));
    if (existing.Resource.Status != EmailProcessingStatus.Unprocessed) return;
}
catch (CosmosException ex) when (ex.StatusCode == HttpStatusCode.NotFound) { }
foreach (var value in fixture.GetProperty("cases").EnumerateArray())
{
    var record = value.Deserialize<CaseDocument>(json)!;
    DocumentRules.Validate(record);
    try { await cases.CreateItemAsync(record, new PartitionKey(record.EntityId)); }
    catch (CosmosException ex) when (ex.StatusCode == HttpStatusCode.Conflict) { }
}
using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
using var graph = await http.PostAsJsonAsync("http://localhost:7101/api/seed", fixture.GetProperty("graph"), json);
graph.EnsureSuccessStatusCode();
using var extraction = await http.PostAsJsonAsync("http://localhost:7102/api/seed",
    new { mailboxId = mailbox, emailId, result = fixture.GetProperty("extraction") }, json);
extraction.EnsureSuccessStatusCode();
await queue.CreateIfNotExistsAsync();
await queue.SendMessageAsync(JsonSerializer.Serialize(new ProcessEmailMessage(mailbox, emailId, emailId), json));
