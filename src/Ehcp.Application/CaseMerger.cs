using Ehcp.Core;

namespace Ehcp.Application;

// Folds an email into an existing case without replacing established facts.
internal static class CaseMerger
{
    public static CaseDocument Merge(
        CaseDocument document,
        ExtractedChild child,
        EmailDocument email,
        GraphEmail source,
        EmailExtraction extraction)
    {
        ArgumentNullException.ThrowIfNull(document);
        ArgumentNullException.ThrowIfNull(child);
        ArgumentNullException.ThrowIfNull(email);
        ArgumentNullException.ThrowIfNull(source);
        ArgumentNullException.ThrowIfNull(extraction);

        return Merge(document, child, new Communication(
            email.Id, email.Direction, email.ReceivedDateTime, source.Subject, extraction.Summary));
    }

    public static CaseDocument Merge(CaseDocument document, ExtractedChild child, Communication communication)
    {
        ArgumentNullException.ThrowIfNull(document);
        ArgumentNullException.ThrowIfNull(child);
        ArgumentNullException.ThrowIfNull(communication);
        DocumentRules.Validate(document);

        return document with
        {
            NhsNumber = document.NhsNumber ?? child.NhsNumber,
            CaseId = document.CaseId ?? child.CaseId,
            DateOfBirth = document.DateOfBirth ?? child.DateOfBirth,
            Communications = MergeCommunications(document.Communications, communication),
            Relationships = MergeRelationships(document.Relationships, child.Relationships, communication.EmailId),
            Attributes = MergeAttributes(document.Attributes, child.Attributes, communication.EmailId)
        };
    }

    private static Communication[] MergeCommunications(
        IEnumerable<Communication> existing,
        Communication incoming)
    {
        var communications = existing.ToList();

        if (communications.All(item => item.EmailId != incoming.EmailId))
            communications.Add(incoming);

        return communications
            .OrderByDescending(item => item.ReceivedDateTime)
            .ToArray();
    }

    private static List<Relationship> MergeRelationships(
        IEnumerable<Relationship> existing,
        IEnumerable<Relationship> incoming,
        string emailId)
    {
        var relationships = existing.ToList();

        foreach (Relationship item in incoming)
        {
            // Omitted contact details do not describe a change. Check every version
            // so replaying an email cannot duplicate a previously appended version.
            bool alreadyKnown = relationships.Any(known =>
                Same(known.Type, item.Type)
                && Same(known.Name, item.Name)
                && (!HasText(item.Email) || Same(known.Email, item.Email))
                && (!HasText(item.Phone) || Same(known.Phone, item.Phone)));

            if (!alreadyKnown)
                relationships.Add(item with { UserStatus = null, SourceEmailId = emailId });
        }

        return relationships;
    }

    private static List<CaseAttribute> MergeAttributes(
        IEnumerable<CaseAttribute> existing,
        IEnumerable<CaseAttribute> incoming,
        string emailId)
    {
        var attributes = existing.ToList();

        foreach (CaseAttribute item in incoming)
        {
            // The same fact already exists: do not duplicate or alter its source.
            if (attributes.Any(known =>
                Same(known.Type, item.Type) && Same(known.Value, item.Value)))
                continue;

            // Older evidence still belongs to the case; its source communication
            // supplies the date without discarding either version of the fact.
            attributes.Add(item with { UserStatus = null, SourceEmailId = emailId });
        }

        return attributes;
    }

    private static bool HasText(string? value) => !string.IsNullOrWhiteSpace(value);

    private static bool Same(string? left, string? right) =>
        string.Equals(left, right, StringComparison.OrdinalIgnoreCase);
}
