using Ehcp.Core;
using Ehcp.Infrastructure;
using Ehcp.Specs.Accuracy;
using Reqnroll;
using Xunit;

namespace Ehcp.Specs.Steps;

// Scores the live Foundry agent against labelled samples. Misses lower the score. Any wrong value fails the scenario.
public sealed partial class GetEmailSteps
{
    private const string SamplesFolder = "extraction-samples";
    private const int MaxProblemRowsInMessage = 50;

    private static readonly HttpClient FoundryHttp = new();

    private sealed record ExtractionSampleEmail(string MailboxId, GraphEmail Email);
    private sealed record ExtractionSample(string Id, ExtractionSampleEmail Email, EmailExtraction Expected);
    private sealed record SampleScore(string SampleId, AccuracyReport Report);
    private sealed record Problem(int Run, string SampleId, FieldResult Field);

    private IReadOnlyList<ExtractionSample> _samples = [];
    private readonly List<IReadOnlyList<SampleScore>> _accuracyRuns = [];

    [Given("the labelled extraction samples")]
    public async Task GivenTheLabelledExtractionSamples()
    {
        var samples = new List<ExtractionSample>();
        foreach (string expectedPath in Directory.GetFiles(DatasetPath(SamplesFolder), "*.expected.json").Order(StringComparer.Ordinal))
        {
            string id = Path.GetFileName(expectedPath)[..^".expected.json".Length];
            var email = await ReadDatasetAsync<ExtractionSampleEmail>($"{SamplesFolder}/{id}.email.json");
            var expected = await ReadDatasetAsync<EmailExtraction>($"{SamplesFolder}/{id}.expected.json");
            samples.Add(new(id, email, expected));
        }
        Assert.NotEmpty(samples);
        _samples = samples;
    }

    [When("the Foundry extraction agent extracts each sample {int} times")]
    public async Task WhenTheFoundryExtractionAgentExtractsEachSample(int runs)
    {
        Assert.NotEmpty(_samples);
        string projectEndpoint = EnvOr("Processing__Extraction__Foundry__ProjectEndpoint", "");
        if (projectEndpoint.Length == 0)
            throw new InvalidOperationException(
                "Set Processing__Extraction__Foundry__ProjectEndpoint, or run with `rake ai_eval`, which sets Processing to foundry mode.");

        string apiKey = EnvOr("Processing__Extraction__Foundry__ApiKey", "");
        if (apiKey.Length == 0)
            throw new InvalidOperationException(
                "Set Processing__Extraction__Foundry__ApiKey, or run with `rake ai_eval`, which requires it.");

        var agent = new FoundryEmailEntityExtractionService(
            FoundryHttp,
            new FoundrySettings { ProjectEndpoint = projectEndpoint, ApiKey = apiKey });

        _accuracyRuns.Clear();
        for (int run = 0; run < runs; run++)
        {
            var scores = new List<SampleScore>();
            foreach (ExtractionSample sample in _samples)
            {
                EmailExtraction actual = await agent.ExtractAsync(sample.Email.MailboxId, sample.Email.Email, default);
                scores.Add(new(sample.Id, ExtractionAccuracyScorer.Score(sample.Expected, actual)));
            }
            _accuracyRuns.Add(scores);
        }
    }

    [Then("the extraction accuracy is at least {int}%")]
    public void ThenTheExtractionAccuracyIsAtLeast(int targetPercent)
    {
        Assert.NotEmpty(_accuracyRuns);
        double target = targetPercent / 100d;
        var runAccuracies = _accuracyRuns.Select(run => Pooled(run.Select(score => score.Report))).ToList();
        double mean = runAccuracies.Average();

        Console.WriteLine(RunSummary(runAccuracies));
        if (mean < target)
            throw new InvalidOperationException(
                $"Extraction accuracy {mean:P2} is below the {targetPercent}% target.{Environment.NewLine}{RunSummary(runAccuracies)}{Environment.NewLine}{FormatProblems(AllProblems())}");
    }

    [Then("no extracted field is wrong")]
    public void ThenNoExtractedFieldIsWrong()
    {
        List<Problem> wrong = AllProblems().Where(problem => problem.Field.Outcome == FieldOutcome.Wrong).ToList();
        if (wrong.Count > 0)
            throw new InvalidOperationException($"{wrong.Count} wrong value(s) extracted.{Environment.NewLine}{FormatProblems(wrong)}");
    }

    private IEnumerable<Problem> AllProblems()
    {
        for (int run = 0; run < _accuracyRuns.Count; run++)
            foreach (SampleScore score in _accuracyRuns[run])
                foreach (FieldResult field in score.Report.Problems)
                    yield return new(run + 1, score.SampleId, field);
    }

    private static double Pooled(IEnumerable<AccuracyReport> reports)
    {
        int correct = 0, denominator = 0;
        foreach (AccuracyReport report in reports)
        {
            correct += report.Correct;
            denominator += report.Denominator;
        }
        return denominator == 0 ? 1d : (double)correct / denominator;
    }

    private string RunSummary(IReadOnlyList<double> runAccuracies) =>
        string.Join(Environment.NewLine, runAccuracies.Select((accuracy, index) =>
            $"Run {index + 1}: accuracy {accuracy:P2}, wrong {CountOutcome(index, FieldOutcome.Wrong)}, missed {CountOutcome(index, FieldOutcome.Missed)}, extra {CountOutcome(index, FieldOutcome.Extra)}"));

    private int CountOutcome(int runIndex, FieldOutcome outcome) =>
        _accuracyRuns[runIndex].Sum(score => score.Report.Fields.Count(field => field.Outcome == outcome));

    private static string FormatProblems(IEnumerable<Problem> problems)
    {
        List<Problem> list = problems.ToList();
        var lines = list.Take(MaxProblemRowsInMessage).Select(problem =>
            $"run {problem.Run} | {problem.SampleId} | {problem.Field.Path} | {problem.Field.Outcome} | expected: {problem.Field.Expected ?? "null"} | actual: {problem.Field.Actual ?? "null"}");
        string table = string.Join(Environment.NewLine, lines);
        return list.Count > MaxProblemRowsInMessage
            ? $"{table}{Environment.NewLine}... {list.Count - MaxProblemRowsInMessage} more row(s) not shown."
            : table;
    }
}
