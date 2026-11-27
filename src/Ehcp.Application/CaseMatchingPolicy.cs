using Ehcp.Core;

namespace Ehcp.Application;

internal static class CaseMatchingPolicy
{
    public static bool Contradicts(ExtractedChild child, CaseDocument candidate)
    {
        StrongIdentifiers candidateIdentifiers = StrongIdentifiers.From(candidate);
        return candidateIdentifiers.HasConflicts
            || StrongIdentifiers.From(child).Contradicts(candidateIdentifiers)
            || (child.DateOfBirth is not null
                && candidate.DateOfBirth is not null
                && child.DateOfBirth != candidate.DateOfBirth);
    }

    public static bool HasStrongMatch(ExtractedChild child, CaseDocument candidate)
    {
        StrongIdentifiers incoming = StrongIdentifiers.From(child);
        StrongIdentifiers existing = StrongIdentifiers.From(candidate);
        return StrongIdentifiers.Definitions.Any(definition =>
            incoming[definition.Type].Intersect(existing[definition.Type], StringComparer.Ordinal).Any());
    }

    // Lower scores require parent corroboration and either name evidence or an exact DOB.
    public static bool IsCorroboratedWeakMatch(ExtractedChild child, CaseDocument candidate, PossibleCaseMatch match) =>
        match.ConfidenceBand is ConfidenceBand.Medium or ConfidenceBand.High
        || (PossibleMatchScorer.HasParentMatch(child, candidate)
            && (PossibleMatchScorer.NameScore(child.Name, candidate.Name) > 0
                || (child.DateOfBirth is not null && child.DateOfBirth == candidate.DateOfBirth)));
}