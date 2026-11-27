using Ehcp.Core;
using Microsoft.Extensions.Logging;

namespace Ehcp.Application;

public sealed class PendingEmailReconciler(
    IPendingEmailLookup lookup,
    IDocumentStore<EmailDocument> emails,
    IDocumentStore<CaseDocument> cases,
    ILogger<PendingEmailReconciler> logger) : IPendingEmailReconciler
{
    private const int MaxWriteAttempts = 5;

    public async Task ReconcileAsync(string mailboxId, CaseDocument createdCase, string triggeringEmailId, CancellationToken ct)
    {
        DocumentRules.ValidateId(mailboxId);
        DocumentRules.ValidateId(triggeringEmailId);
        DocumentRules.Validate(createdCase);
        if (createdCase.CreationEmailId != triggeringEmailId)
            throw new DocumentValidationException("Pending reassessment requires the case's creating email.");

        await foreach (string emailId in lookup.FindCandidatesAsync(mailboxId, createdCase, triggeringEmailId, ct))
        {
            ct.ThrowIfCancellationRequested();
            DocumentRules.ValidateId(emailId);
            if (emailId != triggeringEmailId)
                await ReconcileEmailAsync(mailboxId, emailId, createdCase.EntityId, ct);
        }
    }

    private async Task ReconcileEmailAsync(string mailboxId, string emailId, string entityId, CancellationToken ct)
    {
        for (int attempt = 1; ; attempt++)
        {
            ct.ThrowIfCancellationRequested();
            StoredDocument<EmailDocument> storedEmail;
            try { storedEmail = await emails.ReadAsync(mailboxId, emailId, ct); }
            catch (DocumentStoreException error) when (error.Failure == StoreFailure.NotFound)
            {
                logger.LogDebug("Pending candidate no longer exists; it may have expired since discovery");
                return;
            }
            EmailDocument email = storedEmail.Document;
            DocumentRules.Validate(email);
            if (email.Status != EmailProcessingStatus.Processed || !email.Children.Any(child => child.Status == ChildStatus.PendingMatch))
                return;

            StoredDocument<CaseDocument> storedCase = await cases.ReadAsync(mailboxId, entityId, ct);
            CaseDocument updatedCase = storedCase.Document;
            DocumentRules.Validate(updatedCase);
            ChildResult[] children = email.Children.ToArray();
            bool emailChanged = false;
            bool caseChanged = false;
            for (int index = 0; index < children.Length; index++)
            {
                ChildResult original = children[index];
                if (original.Status != ChildStatus.PendingMatch) continue;
                var child = new ExtractedChild(original.Name, original.NhsNumber, original.CaseId,
                    original.DateOfBirth, original.Relationships, original.Attributes);

                // Historical conflicts are not defined by this feature. Never guess a fold or mutate conflict flags.
                if (StrongIdentifiers.From(child).HasConflicts || CaseMatchingPolicy.Contradicts(child, updatedCase))
                {
                    logger.LogWarning("Pending child has contradictory evidence; leaving its result unchanged");
                    continue;
                }

                PossibleCaseMatch score = PossibleMatchScorer.Score(child, updatedCase);
                if (CaseMatchingPolicy.HasStrongMatch(child, updatedCase)
                    || CaseMatchingPolicy.IsCorroboratedWeakMatch(child, updatedCase, score))
                {
                    children[index] = original with { Status = ChildStatus.Folded, MatchedCaseId = entityId, PossibleCaseMatches = [] };
                    updatedCase = CaseMerger.Merge(updatedCase, child,
                        new Communication(email.Id, email.Direction, email.ReceivedDateTime));
                    caseChanged = true;
                    emailChanged = true;
                }
                else if (score.Score > 0)
                {
                    PossibleCaseMatch[] matches = original.PossibleCaseMatches.Where(match => match.EntityId != entityId)
                        .Append(score).OrderByDescending(match => match.Score).ThenBy(match => match.EntityId, StringComparer.Ordinal).ToArray();
                    if (original.PossibleCaseMatches.SequenceEqual(matches)) continue;
                    children[index] = original with { PossibleCaseMatches = matches };
                    emailChanged = true;
                }
            }
            if (!emailChanged) return;

            EmailDocument updatedEmail = email with { Children = children };
            DocumentRules.Validate(updatedCase);
            DocumentRules.Validate(updatedEmail);
            try
            {
                // Write the case first. If the email write fails, replaying the merge deduplicates facts and communications.
                if (caseChanged)
                    await cases.ReplaceAsync(mailboxId, entityId, updatedCase, storedCase.ETag, ct);
                await emails.ReplaceAsync(mailboxId, emailId, updatedEmail, storedEmail.ETag, ct);
                logger.LogInformation("Pending email reassessed: foldedChildren={FoldedChildren}",
                    children.Count(child => child.Status == ChildStatus.Folded) - email.Children.Count(child => child.Status == ChildStatus.Folded));
                return;
            }
            catch (DocumentStoreException error) when (error.Failure == StoreFailure.PreconditionFailed && attempt < MaxWriteAttempts)
            {
                logger.LogDebug("Pending reassessment encountered a stale ETag; reloading both records, attempt {Attempt}", attempt);
            }
        }
    }
}