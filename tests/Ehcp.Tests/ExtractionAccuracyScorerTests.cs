using Ehcp.Core;
using Xunit;

namespace Ehcp.Specs.Accuracy;

public sealed class ExtractionAccuracyScorerTests
{
    private static readonly Relationship Parent = new("parent", "Sam Example", "sam@example.com", null, ConfidenceBand.High);
    private static readonly CaseAttribute School = new("school", "Hillside Primary School", ConfidenceBand.High);

    [Fact]
    public void IdenticalExtractionScoresFullAccuracy()
    {
        var report = Score(Extraction(Child("Alex Example", "999 222 1113", new DateOnly(2016, 3, 14), [Parent], [School])),
                           Extraction(Child("Alex Example", "999 222 1113", new DateOnly(2016, 3, 14), [Parent], [School])));

        Assert.Equal(1d, report.Accuracy);
        Assert.Empty(report.Problems);
    }

    [Fact]
    public void MissingAttributeIsMissedNotWrong()
    {
        var report = Score(Extraction(Child("Alex Example", attributes: [School])),
                           Extraction(Child("Alex Example")));

        Assert.Equal(1, report.Missed);
        Assert.Equal(0, report.Wrong);
        Assert.True(report.Accuracy < 1d);
    }

    [Fact]
    public void WrongDateOfBirthIsWrong()
    {
        var report = Score(Extraction(Child("Alex Example", dob: new DateOnly(2016, 3, 14))),
                           Extraction(Child("Alex Example", dob: new DateOnly(2016, 3, 15))));

        Assert.Equal(1, report.Wrong);
        Assert.Equal(FieldOutcome.Wrong, report.Problems.Single().Outcome);
    }

    [Fact]
    public void EmailExtractedWhereNoneStatedIsWrong()
    {
        var report = Score(Extraction(Child("Alex Example", rels: [new("parent", "Sam Example", null, null, ConfidenceBand.High)])),
                           Extraction(Child("Alex Example", rels: [Parent])));

        Assert.Equal(1, report.Wrong);
        Assert.Equal(0, report.Missed);
    }

    [Fact]
    public void ChangedAttributeValueIsWrongNotMissedPlusExtra()
    {
        var report = Score(Extraction(Child("Alex Example", attributes: [School])),
                           Extraction(Child("Alex Example", attributes: [new("school", "Hillside Infant School", ConfidenceBand.High)])));

        Assert.Equal(1, report.Wrong);
        Assert.Equal(0, report.Missed);
        Assert.Equal(0, report.Extra);
    }

    [Fact]
    public void WhitespaceAndCaseDifferencesAreNotErrors()
    {
        var report = Score(Extraction(Child("Alex Example", "999 222 1113", rels: [Parent])),
                           Extraction(Child("  alex   example ", "9992221113",
                               rels: [new("parent", "SAM EXAMPLE", " Sam@Example.com ", null, ConfidenceBand.High)])));

        Assert.Equal(1d, report.Accuracy);
        Assert.Empty(report.Problems);
    }

    [Fact]
    public void DfeIdentifierIgnoresSpacing()
    {
        var report = Score(Extraction(Child("Alex Example", attributes: [new("dfeId", "1234 5678", ConfidenceBand.High)])),
                           Extraction(Child("Alex Example", attributes: [new("dfeId", "12345678", ConfidenceBand.High)])));

        Assert.Equal(1d, report.Accuracy);
    }

    [Fact]
    public void MissingChildMarksEveryExpectedField()
    {
        var report = Score(Extraction(Child("Alex Example", dob: new DateOnly(2016, 3, 14))),
                           Extraction());

        Assert.Equal(2, report.Missed);
        Assert.True(report.Accuracy < 1d);
    }

    [Fact]
    public void ExtraChildCountsAgainstScore()
    {
        var report = Score(Extraction(Child("Alex Example")),
                           Extraction(Child("Alex Example"), Child("Ben Other")));

        Assert.Equal(1, report.Extra);
        Assert.True(report.Accuracy < 1d);
    }

    [Fact]
    public void NullExpectedButExtractedNhsNumberIsWrong()
    {
        var report = Score(Extraction(Child("Alex Example")),
                           Extraction(Child("Alex Example", "999 222 1113")));

        Assert.Equal(1, report.Wrong);
    }

    [Fact]
    public void RelevanceIsScored()
    {
        var report = Score(new EmailExtraction([], Relevance: false), new EmailExtraction([], Relevance: true));

        Assert.Equal(1, report.Wrong);
    }

    [Fact]
    public void EmptyExpectationWithEmptyExtractionScoresFullAccuracy()
    {
        var report = Score(new EmailExtraction([], Relevance: false), new EmailExtraction([], Relevance: false));

        Assert.Equal(1d, report.Accuracy);
    }

    private static AccuracyReport Score(EmailExtraction expected, EmailExtraction actual) =>
        ExtractionAccuracyScorer.Score(expected, actual);

    private static EmailExtraction Extraction(params ExtractedChild[] children) => new(children, Relevance: true);

    private static ExtractedChild Child(
        string? name, string? nhs = null, DateOnly? dob = null,
        IReadOnlyList<Relationship>? rels = null, IReadOnlyList<CaseAttribute>? attributes = null) =>
        new(name, nhs, null, dob, rels ?? [], attributes ?? []);
}
