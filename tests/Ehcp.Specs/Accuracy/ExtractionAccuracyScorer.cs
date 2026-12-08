using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using Ehcp.Core;

namespace Ehcp.Specs.Accuracy;

public enum FieldOutcome { Correct, Missed, Wrong, Extra }

public sealed record FieldResult(string Path, FieldOutcome Outcome, string? Expected, string? Actual);

// Each expected field is correct, missed or wrong. Each extracted field with no expected counterpart is extra.
public sealed record AccuracyReport(IReadOnlyList<FieldResult> Fields)
{
    public int Correct => Count(FieldOutcome.Correct);
    public int Missed => Count(FieldOutcome.Missed);
    public int Wrong => Count(FieldOutcome.Wrong);
    public int Extra => Count(FieldOutcome.Extra);
    public int Denominator => Correct + Missed + Wrong + Extra;
    public double Accuracy => Denominator == 0 ? 1d : (double)Correct / Denominator;
    public IEnumerable<FieldResult> Problems => Fields.Where(result => result.Outcome != FieldOutcome.Correct);

    private int Count(FieldOutcome outcome) => Fields.Count(result => result.Outcome == outcome);
}

// Scores an extraction against a labelled expectation. Summary, rationale and confidence bands are not scored.
public static class ExtractionAccuracyScorer
{
    private enum Kind { Text, Identifier, Email, Phone, Plain }

    private static readonly HashSet<string> IdentifierAttributes = new(StringComparer.Ordinal) { "dfeId", "mosaicId", "synergyId" };

    public static AccuracyReport Score(EmailExtraction expected, EmailExtraction actual)
    {
        var results = new List<FieldResult>();
        Scalar(results, "relevance", expected.Relevance?.ToString(), actual.Relevance?.ToString(), Kind.Plain);
        ScoreChildren(results, expected.Children ?? [], actual.Children ?? []);
        return new AccuracyReport(results);
    }

    private static void ScoreChildren(List<FieldResult> results, IReadOnlyList<ExtractedChild> expected, IReadOnlyList<ExtractedChild> actual)
    {
        var unmatched = actual.Select((child, index) => (Child: child, Index: index)).ToList();
        for (int i = 0; i < expected.Count; i++)
        {
            string path = $"children[{i}]";
            int slot = FindChild(unmatched, expected[i]);
            if (slot < 0)
            {
                MissingChild(results, path, expected[i]);
                continue;
            }
            ExtractedChild child = unmatched[slot].Child;
            unmatched.RemoveAt(slot);
            ScoreChild(results, path, expected[i], child);
        }
        foreach (var (child, index) in unmatched)
            ExtraChild(results, $"actual children[{index}]", child);
    }

    private static int FindChild(List<(ExtractedChild Child, int Index)> candidates, ExtractedChild expected)
    {
        string? name = Norm(Kind.Text, expected.Name);
        if (name is not null)
        {
            int byName = candidates.FindIndex(candidate => Norm(Kind.Text, candidate.Child.Name) == name);
            if (byName >= 0) return byName;
        }
        string? nhs = Norm(Kind.Identifier, expected.NhsNumber);
        return nhs is null ? -1 : candidates.FindIndex(candidate => Norm(Kind.Identifier, candidate.Child.NhsNumber) == nhs);
    }

    private static void ScoreChild(List<FieldResult> results, string path, ExtractedChild expected, ExtractedChild actual)
    {
        Scalar(results, $"{path}.name", expected.Name, actual.Name, Kind.Text);
        Scalar(results, $"{path}.nhsNumber", expected.NhsNumber, actual.NhsNumber, Kind.Identifier);
        Scalar(results, $"{path}.dateOfBirth", DateText(expected.DateOfBirth), DateText(actual.DateOfBirth), Kind.Plain);
        ScoreRelationships(results, path, expected.Relationships ?? [], actual.Relationships ?? []);
        ScoreAttributes(results, path, expected.Attributes ?? [], actual.Attributes ?? []);
    }

    private static void MissingChild(List<FieldResult> results, string path, ExtractedChild expected)
    {
        int before = results.Count;
        Missing(results, $"{path}.name", expected.Name, Kind.Text);
        Missing(results, $"{path}.nhsNumber", expected.NhsNumber, Kind.Identifier);
        Missing(results, $"{path}.dateOfBirth", DateText(expected.DateOfBirth), Kind.Plain);
        foreach (Relationship relationship in expected.Relationships ?? [])
            results.Add(new(path, FieldOutcome.Missed, RelationshipLabel(relationship), null));
        foreach (CaseAttribute attribute in expected.Attributes ?? [])
            results.Add(new(path, FieldOutcome.Missed, AttributeLabel(attribute), null));
        if (results.Count == before)
            results.Add(new(path, FieldOutcome.Missed, "(unnamed child)", null));
    }

    private static void ExtraChild(List<FieldResult> results, string path, ExtractedChild actual)
    {
        int before = results.Count;
        Extra(results, $"{path}.name", actual.Name);
        Extra(results, $"{path}.nhsNumber", actual.NhsNumber);
        Extra(results, $"{path}.dateOfBirth", DateText(actual.DateOfBirth));
        foreach (Relationship relationship in actual.Relationships ?? [])
            results.Add(new(path, FieldOutcome.Extra, null, RelationshipLabel(relationship)));
        foreach (CaseAttribute attribute in actual.Attributes ?? [])
            results.Add(new(path, FieldOutcome.Extra, null, AttributeLabel(attribute)));
        if (results.Count == before)
            results.Add(new(path, FieldOutcome.Extra, null, "(empty child)"));
    }

    private static void ScoreRelationships(List<FieldResult> results, string path, IReadOnlyList<Relationship> expected, IReadOnlyList<Relationship> actual)
    {
        foreach (var pair in Pair(expected.Count, actual.Count,
                     (e, a) => Same(Kind.Plain, expected[e].Type, actual[a].Type) && Same(Kind.Text, expected[e].Name, actual[a].Name),
                     (e, a) => Same(Kind.Plain, expected[e].Type, actual[a].Type)))
        {
            string itemPath = $"{path}.relationships[{pair.Expected}]";
            if (pair.Actual < 0)
            {
                results.Add(new(itemPath, FieldOutcome.Missed, RelationshipLabel(expected[pair.Expected]), null));
                continue;
            }
            if (pair.Expected < 0)
            {
                results.Add(new($"{path}.relationships[actual {pair.Actual}]", FieldOutcome.Extra, null, RelationshipLabel(actual[pair.Actual])));
                continue;
            }
            Relationship e = expected[pair.Expected];
            Relationship a = actual[pair.Actual];
            string identity = RelationshipLabel(e);
            results.Add(new(itemPath, pair.Exact ? FieldOutcome.Correct : FieldOutcome.Wrong, identity, RelationshipLabel(a)));
            Scalar(results, $"{itemPath}.email", e.Email, a.Email, Kind.Email);
            Scalar(results, $"{itemPath}.phone", e.Phone, a.Phone, Kind.Phone);
        }
    }

    private static void ScoreAttributes(List<FieldResult> results, string path, IReadOnlyList<CaseAttribute> expected, IReadOnlyList<CaseAttribute> actual)
    {
        foreach (var pair in Pair(expected.Count, actual.Count,
                     (e, a) => Same(Kind.Plain, expected[e].Type, actual[a].Type) && Same(KindFor(expected[e].Type), expected[e].Value, actual[a].Value),
                     (e, a) => Same(Kind.Plain, expected[e].Type, actual[a].Type)))
        {
            string itemPath = $"{path}.attributes[{pair.Expected}]";
            if (pair.Actual < 0)
            {
                results.Add(new(itemPath, FieldOutcome.Missed, AttributeLabel(expected[pair.Expected]), null));
                continue;
            }
            if (pair.Expected < 0)
            {
                results.Add(new($"{path}.attributes[actual {pair.Actual}]", FieldOutcome.Extra, null, AttributeLabel(actual[pair.Actual])));
                continue;
            }
            results.Add(new(itemPath, pair.Exact ? FieldOutcome.Correct : FieldOutcome.Wrong,
                AttributeLabel(expected[pair.Expected]), AttributeLabel(actual[pair.Actual])));
        }
    }

    // Pass 1 pairs exact matches. Pass 2 pairs remaining items of the same type, so a changed value is wrong, not missed plus extra.
    private static List<(int Expected, int Actual, bool Exact)> Pair(
        int expectedCount, int actualCount, Func<int, int, bool> exact, Func<int, int, bool> sameType)
    {
        var pairs = new List<(int Expected, int Actual, bool Exact)>();
        var usedActual = new HashSet<int>();
        var unpairedExpected = new List<int>();
        for (int e = 0; e < expectedCount; e++)
        {
            int a = FirstFree(actualCount, usedActual, candidate => exact(e, candidate));
            if (a >= 0) { usedActual.Add(a); pairs.Add((e, a, true)); }
            else unpairedExpected.Add(e);
        }
        foreach (int e in unpairedExpected)
        {
            int a = FirstFree(actualCount, usedActual, candidate => sameType(e, candidate));
            if (a >= 0) { usedActual.Add(a); pairs.Add((e, a, false)); }
            else pairs.Add((e, -1, false));
        }
        for (int a = 0; a < actualCount; a++)
            if (!usedActual.Contains(a)) pairs.Add((-1, a, false));
        return pairs;
    }

    private static int FirstFree(int count, HashSet<int> used, Func<int, bool> predicate)
    {
        for (int i = 0; i < count; i++)
            if (!used.Contains(i) && predicate(i)) return i;
        return -1;
    }

    private static void Scalar(List<FieldResult> results, string path, string? expected, string? actual, Kind kind)
    {
        string? e = Norm(kind, expected);
        string? a = Norm(kind, actual);
        FieldOutcome outcome = (e, a) switch
        {
            (null, null) => FieldOutcome.Correct,
            (null, _) => FieldOutcome.Wrong,
            (_, null) => FieldOutcome.Missed,
            _ => e == a ? FieldOutcome.Correct : FieldOutcome.Wrong
        };
        results.Add(new(path, outcome, expected, actual));
    }

    private static void Missing(List<FieldResult> results, string path, string? expected, Kind kind)
    {
        if (Norm(kind, expected) is not null)
            results.Add(new(path, FieldOutcome.Missed, expected, null));
    }

    private static void Extra(List<FieldResult> results, string path, string? actual)
    {
        if (!string.IsNullOrWhiteSpace(actual))
            results.Add(new(path, FieldOutcome.Extra, null, actual));
    }

    private static bool Same(Kind kind, string? left, string? right) => Norm(kind, left) == Norm(kind, right);

    private static Kind KindFor(string attributeType) =>
        IdentifierAttributes.Contains(attributeType) ? Kind.Identifier : Kind.Text;

    private static string? Norm(Kind kind, string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return null;
        string text = value.Normalize(NormalizationForm.FormC).Trim();
        string? result = kind switch
        {
            Kind.Text => Regex.Replace(text, @"\s+", " ").ToLowerInvariant(),
            Kind.Identifier => Regex.Replace(text, @"\s+", "").ToUpperInvariant(),
            Kind.Email => Regex.Replace(text, @"\s+", "").ToLowerInvariant(),
            Kind.Phone => new string(text.Where(c => char.IsDigit(c) || c == '+').ToArray()),
            _ => text.ToLowerInvariant()
        };
        return string.IsNullOrEmpty(result) ? null : result;
    }

    private static string? DateText(DateOnly? date) => date?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    private static string RelationshipLabel(Relationship relationship) => $"{relationship.Type}: {relationship.Name}";

    private static string AttributeLabel(CaseAttribute attribute) => $"{attribute.Type}: {attribute.Value}";
}
