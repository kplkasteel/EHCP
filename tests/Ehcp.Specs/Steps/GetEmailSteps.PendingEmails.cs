using System.Diagnostics;
using System.Text.Json;
using System.Text.Json.Nodes;
using Reqnroll;
using Xunit;

namespace Ehcp.Specs.Steps;

// Checks a list of seeded emails after a case is created. The product may update earlier emails after the
// email that created the case is Processed, so the step waits until every email matches or the time runs out.
public sealed partial class GetEmailSteps
{
    private static readonly TimeSpan PendingEmailsTimeout = TimeSpan.FromSeconds(10);

    [Then("the earlier emails should be retrieved matching {string}")]
    public async Task ThenTheEarlierEmailsShouldBeRetrievedMatching(string dataset)
    {
        JsonArray expectedEmails = JsonNode.Parse(await RenderDatasetAsync(dataset))!.AsArray();
        Assert.NotEmpty(expectedEmails);
        foreach (JsonNode? email in expectedEmails) ResolveEmailCaseIds(email!);

        var watch = Stopwatch.StartNew();
        string? mismatch;
        do
        {
            mismatch = await FirstEmailMismatchAsync(dataset, expectedEmails);
            if (mismatch is null)
            {
                _output.WriteLine($"[EARLIER EMAILS] {watch.ElapsedMilliseconds} ms, {expectedEmails.Count} matched '{dataset}'");
                return;
            }
            await Task.Delay(TimeSpan.FromMilliseconds(100));
        } while (watch.Elapsed < PendingEmailsTimeout);
        Assert.Fail(mismatch);
    }

    private async Task<string?> FirstEmailMismatchAsync(string dataset, JsonArray expectedEmails)
    {
        foreach (JsonNode? expectedEmail in expectedEmails)
        {
            JsonNode expected = expectedEmail!.DeepClone();
            string emailId = expected["id"]!.GetValue<string>();
            using HttpResponseMessage response = await _http.GetAsync(
                $"/api/mailboxes/{Uri.EscapeDataString(_mailboxId)}/emails/{Uri.EscapeDataString(emailId)}");
            Assert.Equal(System.Net.HttpStatusCode.OK, response.StatusCode);
            JsonNode actual = JsonNode.Parse(await response.Content.ReadAsStringAsync())!;
            AssertSameReceivedDateTime(expected, actual);
            ProjectAttributes(expected, actual);
            if (JsonNode.DeepEquals(expected, actual)) continue;

            var options = new JsonSerializerOptions { WriteIndented = true };
            return $"Email '{emailId}' did not match '{dataset}'.\n" +
                $"Expected:\n{expected.ToJsonString(options)}\n" +
                $"Actual:\n{actual.ToJsonString(options)}";
        }
        return null;
    }

    // The created case has a generated ID, so its alias is replaced by the ID of the case the email created.
    private void ResolveEmailCaseIds(JsonNode email)
    {
        foreach (JsonNode? child in email["children"]!.AsArray())
        {
            if (child!["matchedCaseId"] is JsonNode matchedCaseId)
                child["matchedCaseId"] = ResolveCaseId(matchedCaseId.GetValue<string>());
            foreach (JsonNode? match in child["possibleCaseMatches"]!.AsArray())
                match!["entityId"] = ResolveCaseId(match["entityId"]!.GetValue<string>());
        }
    }
}
