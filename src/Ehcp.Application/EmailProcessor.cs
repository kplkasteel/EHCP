using Ehcp.Core;
using Microsoft.Extensions.Logging;

namespace Ehcp.Application;

/// <summary>
/// Coordinates email retrieval, extraction, matching, pending-email reconciliation and processing-state persistence.
/// </summary>
public sealed class EmailProcessor(
    IGraphAPIService graph,
    IEmailEntityExtractionService extractor,
    IMatchingService matching,
    IDocumentStore<EmailDocument> emails,
    IDocumentStore<CaseDocument> cases,
    IPendingEmailReconciler pendingEmails,
    ILogger<EmailProcessor> logger) : IEmailProcessor
{
    /// <inheritdoc />
    public async Task ProcessAsync(ProcessEmailMessage message, CancellationToken ct)
    {
        ArgumentNullException.ThrowIfNull(message);
        ct.ThrowIfCancellationRequested();
        DocumentRules.ValidateId(message.MailboxId);
        DocumentRules.ValidateId(message.EmailId);
        if (string.IsNullOrWhiteSpace(message.GraphMessageId))
        {
            throw new DocumentValidationException("graphMessageId is required.");
        }

        StoredDocument<EmailDocument> storedEmail = await ReadOrCreateAsync(message, ct);
        if (storedEmail.Document.Status is EmailProcessingStatus.Processed or EmailProcessingStatus.Discarded)
        {
            logger.LogDebug("Email already has terminal status {ProcessingStatus}; skipping", storedEmail.Document.Status);
            return;
        }

        storedEmail = await emails.ReplaceAsync(
            message.MailboxId,
            message.EmailId,
            storedEmail.Document with { Status = EmailProcessingStatus.Processing, Rationale = null },
            storedEmail.ETag,
            ct);

        try
        {
            logger.LogDebug("Retrieving Graph message");
            GraphEmail source = await graph.GetEmailAsync(message.MailboxId, message.GraphMessageId, ct)
                ?? throw new DocumentValidationException("Graph returned an empty email.");
            if (source.Id != message.GraphMessageId)
            {
                throw new DocumentValidationException("Graph returned a different message.");
            }

            logger.LogDebug("Running extraction");
            EmailExtraction extraction = await extractor.ExtractAsync(message.MailboxId, source, ct)
                ?? throw new DocumentValidationException("Extraction returned an empty result.");
            IReadOnlyList<ExtractedChild> extractedChildren = extraction.Children
                ?? throw new DocumentValidationException("Extraction children are required.");
            if (extractedChildren.Any(child => child is null))
            {
                throw new DocumentValidationException("Extraction children must be an array without null entries.");
            }

            EmailDocument email = storedEmail.Document with
            {
                ConversationId = source.ConversationId,
                Direction = source.Direction,
                ReceivedDateTime = source.ReceivedDateTime,
                Children = [.. extractedChildren.Select(child => new ChildResult(
                    child.Name,
                    ChildStatus.Unprocessed,
                    child.NhsNumber,
                    child.CaseId,
                    child.DateOfBirth,
                    null,
                    [],
                    child.Relationships,
                    child.Attributes))]
            };

            // Validate the whole extraction before matching can write cases.
            DocumentRules.Validate(email);
            logger.LogInformation("Extraction completed: {ChildCount} children, relevant={IsRelevant}",
                extractedChildren.Count, extraction.Relevance);

            if (extraction.Relevance == false)
            {
                string rationale = string.IsNullOrWhiteSpace(extraction.Rationale)
                    ? "Email was marked as not relevant."
                    : extraction.Rationale;
                await DiscardEmailAsync(message, storedEmail, email with { Children = [] }, rationale, ct);
                logger.LogInformation("Email discarded: extraction flagged it as irrelevant");
                return;
            }

            if (extractedChildren.Count == 0)
            {
                await DiscardEmailAsync(
                    message, storedEmail, email, "No child information was extracted from the email.", ct);
                logger.LogInformation("Email discarded: no child extracted");
                return;
            }

            List<ChildResult> matchedChildren = await MatchChildrenAsync(
                message.MailboxId, email, source, extraction, extractedChildren, ct);
            await ReconcileCreatedCasesAsync(message, matchedChildren, ct);

            email = email with { Children = matchedChildren, Status = EmailProcessingStatus.Processed };
            DocumentRules.Validate(email);
            await emails.ReplaceAsync(message.MailboxId, message.EmailId, email, storedEmail.ETag, ct);
            logger.LogInformation("Email persisted as Processed");
        }
        catch (Exception) when (!ct.IsCancellationRequested)
        {
            // The outer ProcessEmailFunction logs the exception once with the email scope.
            // Preserve the existing Failed state update and queue retry/poison behavior.
            try
            {
                await emails.ReplaceAsync(
                    message.MailboxId,
                    message.EmailId,
                    storedEmail.Document with { Status = EmailProcessingStatus.Failed, Rationale = null },
                    storedEmail.ETag,
                    ct);
            }
            catch (DocumentStoreException error) when (error.Failure == StoreFailure.PreconditionFailed)
            {
                // Another writer owns the latest email state; preserve it and rethrow the processing failure.
            }

            throw;
        }
    }

    private async Task DiscardEmailAsync(
        ProcessEmailMessage message,
        StoredDocument<EmailDocument> storedEmail,
        EmailDocument email,
        string rationale,
        CancellationToken ct)
    {
        EmailDocument discardedEmail = email with
        {
            Status = EmailProcessingStatus.Discarded,
            Rationale = rationale
        };
        DocumentRules.Validate(discardedEmail);
        await emails.ReplaceAsync(message.MailboxId, message.EmailId, discardedEmail, storedEmail.ETag, ct);
    }

    private async Task<List<ChildResult>> MatchChildrenAsync(
        string mailboxId,
        EmailDocument email,
        GraphEmail source,
        EmailExtraction extraction,
        IReadOnlyList<ExtractedChild> extractedChildren,
        CancellationToken ct)
    {
        var matchedChildren = new List<ChildResult>();
        foreach (ExtractedChild child in extractedChildren)
        {
            ChildResult childResult = await matching.MatchAsync(mailboxId, email, source, extraction, child, ct);
            matchedChildren.Add(childResult);
            // Log status and score summary only; no names, NHS numbers or DOB.
            logger.LogInformation(
                "Child matching completed: status={ChildStatus}, possibleMatches={CandidateCount}, highestScore={HighestScore}",
                childResult.Status,
                childResult.PossibleCaseMatches.Count,
                childResult.PossibleCaseMatches.Count > 0
                    ? childResult.PossibleCaseMatches.Max(candidate => candidate.Score)
                    : null);
        }

        return matchedChildren;
    }

    private async Task<StoredDocument<EmailDocument>> ReadOrCreateAsync(ProcessEmailMessage message, CancellationToken ct)
    {
        try
        {
            return await emails.ReadAsync(message.MailboxId, message.EmailId, ct);
        }
        catch (DocumentStoreException error) when (error.Failure == StoreFailure.NotFound)
        {
            var placeholder = new EmailDocument(
                message.EmailId, message.EmailId, Direction.inbound, DateTimeOffset.UtcNow, []);
            try
            {
                return await emails.CreateAsync(message.MailboxId, placeholder, ct);
            }
            catch (DocumentStoreException conflict) when (conflict.Failure == StoreFailure.Conflict)
            {
                return await emails.ReadAsync(message.MailboxId, message.EmailId, ct);
            }
        }
    }

    private async Task ReconcileCreatedCasesAsync(
            ProcessEmailMessage message,
        IReadOnlyList<ChildResult> matchedChildren,
        CancellationToken ct)
    {
        IEnumerable<string> matchedCaseIds = matchedChildren
            .Where(child => child.Status == ChildStatus.Folded)
            .Select(child => child.MatchedCaseId
                ?? throw new DocumentValidationException("A folded child requires matchedCaseId."))
            .Distinct(StringComparer.Ordinal);

        foreach (string entityId in matchedCaseIds)
        {
            CaseDocument matchedCase = (await cases.ReadAsync(message.MailboxId, entityId, ct)).Document;
            // Creation provenance survives a partial write; a retry may now find this case through normal matching.
            if (matchedCase.CreationEmailId == message.EmailId)
            {
                await pendingEmails.ReconcileAsync(message.MailboxId, matchedCase, message.EmailId, ct);
            }
        }
    }
}