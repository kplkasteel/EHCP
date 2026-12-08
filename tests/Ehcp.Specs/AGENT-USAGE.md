# Extraction agent: usage, deploy and tests

This guide covers the Azure AI Foundry agent `ehcp-test-agent-gpt`, which performs email entity extraction for the Processing function. It is written for engineers new to the agent. It explains what the agent does, how to run its tests, how to deploy changes, and how to add labelled samples that the accuracy gate scores.

## Summary

- The agent is the production extraction service in `foundry` mode. In `mock` mode (the default), the local MockExtraction service is used instead.
- Instructions and the structured output schema live in source control under `agents/extraction/`. They are published to Foundry with `rake agent:deploy`, independently of app deploys.
- Runtime calls to Foundry authenticate with an API key, sent in the `api-key` header. The key comes from `Processing__Extraction__Foundry__ApiKey` and is never committed. Deploy still uses Entra ID through `az login`.
- Real-agent tests carry one of two tags. `@integration` (the real extraction scenario) runs with `rake integration`. `@ai_eval` (the accuracy gate) runs with `rake ai_eval`. Both are excluded from `rake specs` and `rake go`.
- Two test groups call the live agent: the real extraction scenario and the accuracy gate. Both are described under [What the tests cover](#what-the-tests-cover).

## Start here

Work through these in order the first time you use the agent:

1. Read [Summary](#summary) and [How extraction works at runtime](#how-extraction-works-at-runtime).
2. Run `rake unit`. It needs nothing external and checks the adapter and the accuracy scorer.
3. Set `Processing__Extraction__Foundry__ApiKey` to a Foundry API key for the project. Use `az login` only for `rake agent:deploy`.
4. Run `rake integration` and `rake ai_eval`. Both call the live agent, so they take longer and cost real calls. Expect every scenario in both to pass.
5. To extend the accuracy set, follow [Adding a labelled sample](#adding-a-labelled-sample).

## Files involved

| Path | Purpose |
|------|---------|
| `agents/extraction/instructions.md` | Agent prompt. Requires Structured Outputs, no markdown, no extra properties, and the allowed attribute types and confidence bands. |
| `agents/extraction/response-schema.json` | JSON schema for the agent output (`additionalProperties: false` throughout). Matches the `EmailExtraction` record. |
| `rakelib/agent.rake` | `rake agent:deploy`. Publishes a new agent version from the two files above. |
| `rakelib/test.rake` | `rake integration` runs the `@integration` tag and `rake ai_eval` runs the `@ai_eval` tag. Both set Processing to `foundry` mode. `rake specs`, `rake go` and `rake test_remote` exclude both tags. |
| `src/Ehcp.Infrastructure/FoundryEmailEntityExtractionService.cs` | Foundry adapter. Calls the Responses API and rejects output with unknown properties. |
| `src/Ehcp.Infrastructure/ProcessingDependencyInjection.cs` | Selects the adapter from `Processing:Extraction:Mode`. Validates the settings at startup. |
| `src/Ehcp.Infrastructure/ProcessingSettings.cs` | `ExtractionSettings` (`Mode`, `Endpoint`, `Foundry`) and `FoundrySettings` (`ProjectEndpoint`, `AgentName`, `ApiKey`). |
| `src/Ehcp.Processing/appsettings.json` | Default configuration: `Mode` is `mock`. Foundry endpoint and agent name are set here, with no key. |
| `tests/Ehcp.Specs/Features/RealAiExtraction.feature` | `@integration` scenario: email goes through the real agent, is matched and stored. |
| `tests/Ehcp.Specs/Features/ExtractionAccuracy.feature` | `@ai_eval` accuracy gate: scores every labelled sample three times against the live agent. |
| `tests/Ehcp.Specs/Steps/GetEmailSteps.Accuracy.cs` | Steps for the accuracy gate. Loads the samples, runs the agent, applies the gate and builds the failure report. |
| `tests/Ehcp.Specs/Steps/GetEmailSteps.Processing.cs` | Shared processing steps. Includes the guard that fails if a foundry scenario runs in mock mode. |
| `tests/Ehcp.Specs/Steps/GetEmailSteps.CaseCreation.cs` | Comparison helper. Accepts either confidence band when the expected value is an array. |
| `tests/Ehcp.Specs/Accuracy/ExtractionAccuracyScorer.cs` | Scores one extraction against its labelled expected value, field by field. |
| `tests/Ehcp.Specs/Hooks/LocalTestStack.cs` | Passes `Processing__Extraction__Mode` to the Processing host. |
| `tests/Ehcp.Specs/data/extraction-samples/<id>.email.json` | Accuracy gate input: a mailbox and an email, as Processing would receive it. |
| `tests/Ehcp.Specs/data/extraction-samples/<id>.expected.json` | Accuracy gate label: the correct `EmailExtraction` for that email. |
| `tests/Ehcp.Specs/data/scenario-1-single-child-foundry-expected-result.json` | Expected stored result for the RealAiExtraction scenario. |
| `tests/Ehcp.Tests/ExtractionAccuracyScorerTests.cs` | Unit tests for the scorer. Run under `rake unit`. |
| `tests/Ehcp.Tests/FoundryEmailEntityExtractionServiceTests.cs` | Unit tests for the Foundry adapter. Run under `rake unit`. |

## Configuration

| Setting | Default | Where set |
|---------|---------|-----------|
| `Processing:Extraction:Mode` | `mock` | `appsettings.json`. `rake integration` and `rake ai_eval` override it to `foundry`. |
| `Processing:Extraction:Foundry:ProjectEndpoint` | The project URL committed in appsettings.json | `appsettings.json`. `rake integration` and `rake ai_eval` set the environment variable only if it is unset. |
| `Processing:Extraction:Foundry:ApiKey` | None. Required when Mode is `foundry` | Environment variable `Processing__Extraction__Foundry__ApiKey`. Never committed. `rake integration` and `rake ai_eval` abort if it is unset. |
| `Processing:Extraction:Foundry:AgentName` | `ehcp-test-agent-gpt` | `appsettings.json` and `agent.rake` environment override |
| `FOUNDRY_AGENT_MODEL` | `gpt-4.1-mini` | Environment variable, read by `agent:deploy` |

The Foundry project URL has the form `https://<resource>.services.ai.azure.com/api/projects/<project>`.

## Deploying the agent

`rake agent:deploy` publishes a new version of the agent. It does not change the app.

1. Sign in with `az login`. The deploy task requests a token for `https://ai.azure.com`.
2. The task reads `instructions.md` and `response-schema.json`.
3. It posts a `prompt` definition to `{ProjectEndpoint}/agents/{AgentName}/versions?api-version=v1`.
4. The definition sets `temperature: 0` and `text.format` to a strict `json_schema` named `email_extraction`.
5. Foundry returns the new version number. The previous version stays available.

```mermaid
sequenceDiagram
    actor Dev as Developer
    participant Rake as rake agent:deploy
    participant AZ as Azure CLI
    participant F as Foundry project
    Dev->>Rake: rake agent:deploy
    Rake->>AZ: az account get-access-token (ai.azure.com)
    AZ-->>Rake: Entra token
    Rake->>Rake: Read instructions.md and response-schema.json
    Rake->>F: POST /agents/ehcp-test-agent-gpt/versions
    F-->>Rake: New agent version
    Rake-->>Dev: Deployed version
```

The deploy is independent of the app. Change the agent by editing `agents/extraction/` in a pull request, then run `rake agent:deploy`.

## How extraction works at runtime

- Processing reads the email from the queue and fetches it from Graph.
- In `mock` mode it calls `HttpEmailEntityExtractionService`, which posts to the MockExtraction endpoint.
- In `foundry` mode it calls `FoundryEmailEntityExtractionService`:
  - It sends the configured API key in the `api-key` header. No token is requested.
  - It posts the email to `{ProjectEndpoint}/openai/v1/responses` with `agent_reference`. The instructions and schema come from the agent version, so the request carries only the email.
  - It reads the `output_text` message and deserialises it into `EmailExtraction` with unknown properties disallowed. Any extra property fails the call.
- Matching and storage then run as before. Confidence bands from the agent are stored as returned.

```mermaid
sequenceDiagram
    participant Q as Processing queue
    participant P as Processing host
    participant G as Graph API
    participant F as Foundry agent
    participant C as Cosmos DB
    Q->>P: ProcessEmail message
    P->>G: Get email
    G-->>P: Email
    P->>F: Responses API with agent_reference (email only)
    F-->>P: Structured output (JSON matching schema)
    P->>P: Deserialise, strict (no extra properties)
    P->>C: Match and store case, email status Processed
```

## Components

```mermaid
flowchart LR
    subgraph Repo
        I[agents/extraction<br/>instructions.md, response-schema.json]
        R[rakelib/agent.rake]
        T[rakelib/test.rake]
        S[Specs features and steps]
        L[data/extraction-samples/*]
    end
    subgraph Azure
        A[Foundry agent<br/>ehcp-test-agent-gpt]
    end
    R -->|agent:deploy| A
    I --> R
    T -->|rake integration / rake ai_eval| S
    S --> D
    S --> L
    S -->|evaluation and accuracy steps| A
    P[Processing host] -->|foundry mode| A
```

## Running the tests

| Command | Runs | Needs |
|---------|------|-------|
| `rake unit` | Unit and API tests, including the scorer and adapter tests | Nothing external |
| `rake go` | Unit tests, then all non-integration specs in mock mode | Azurite (started by the task) |
| `rake integration` | Only `@integration` specs: the real extraction scenario (queue, real agent, matching and storage) | `Processing__Extraction__Foundry__ProjectEndpoint` and `Processing__Extraction__Foundry__ApiKey` set. Services started by the hooks. |
| `rake ai_eval` | Only `@ai_eval` specs, against the real agent: accuracy gate | Same as `rake integration`. |

Run `rake agent:deploy` before `rake integration` or `rake ai_eval` if the agent files have changed. Both tasks use whatever version is live.

`rake integration` and `rake ai_eval` make live calls on every run. The accuracy gate alone makes three calls per sample, so each new sample adds three calls to every run.

## What the tests cover

### Real extraction scenario (`RealAiExtraction.feature`)

- Run with `rake integration`.
- A seeded email goes through queue, real agent, matching and storage.
- The stored result is compared to `scenario-1-single-child-foundry-expected-result.json`.
- Relationship `confidenceBand` accepts `VeryHigh` or `High`, because the agent varies between these bands. Temperature is 0 but output is not guaranteed identical.
- The scenario fails fast if it runs with Processing in `mock` mode.

### Accuracy gate (`ExtractionAccuracy.feature`)

Runs every labelled sample through the live agent three times and scores each field. Run with `rake ai_eval`. Details are in [Extraction accuracy gate](#extraction-accuracy-gate).

## Acceptance criteria

| AC | Requirement | How it is met |
|----|-------------|---------------|
| AC1 | Instructions in source control, changed by pull request | `agents/extraction/instructions.md` |
| AC2 | Output schema in source control, defines all fields | `agents/extraction/response-schema.json` |
| AC3 | Responses match the schema, no markdown or extra properties | Strict deserialisation in the adapter (`FoundryEmailEntityExtractionServiceTests`) and the accuracy gate |
| AC4 | Prompts deployed independently of knowledge sources | `rake agent:deploy`, separate from app deploy |
| AC5 | Instructions require Structured Outputs | `instructions.md` and `text.format` in the agent definition |
| AC6 | Evaluation tests for quality and schema adherence | `ExtractionAccuracy.feature` and `extraction-samples/` |

## Extraction accuracy gate

The accuracy gate measures how closely the live agent matches labelled answers across a set of samples. It fails the build when the agent misses too many fields or returns any wrong value.

### How the gate works

1. The `Given` step loads every `<id>.expected.json` in `extraction-samples/` and its matching `<id>.email.json`. Sample order is alphabetical by id.
2. The `When` step sends each email to the live agent three times, using the same Foundry adapter Processing uses.
3. The scorer compares each response with its label, field by field (see [Scoring](#scoring)).
4. The `Then` steps apply two checks:
   - Mean accuracy across the three runs is at least 99%.
   - No field in any run is `wrong`.

The gate fails if either check fails. Any wrong value fails the scenario, even if the mean accuracy passes.

### Scoring

Each expected field is scored as one of:

- **correct**: the agent returned the expected value.
- **missed**: the expected value is present in the label, but the agent returned nothing for it.
- **wrong**: the agent returned a different value.

Each item the agent returns with no matching expected item is **extra**.

Score = correct / (correct + missed + wrong + extra). Counts are pooled over all samples, so a run's accuracy is total correct divided by total scored items across its samples. The gate then takes the mean of the three runs.

Missed and extra items lower the score. Wrong values lower the score and also fail the scenario outright.

Scored fields: relevance, child name, NHS number, date of birth, relationship name, email and phone, and attributes including `dfeId`, `mosaicId` and `synergyId`. Summary, rationale and confidence bands are not scored.

### Scoring examples

Both examples use the full labelled set. The outputs are hypothetical and chosen to show the arithmetic. They are not from a live run.

The set has 23 scored fields when every field is correct:

| Sample | Scored fields | Fields |
|--------|---------------|--------|
| `alex-single-child-dob` | 7 | Relevance, child name, NHS number, date of birth, relationship, relationship email, relationship phone |
| `out-of-office` | 1 | Relevance |
| `two-children-parent` | 15 | Relevance, plus per child: name, NHS number, date of birth, relationship, relationship email, relationship phone, school |

A `null` label still counts. If the label is `null` and the agent also returns nothing, the field scores Correct.

#### Example 1: runs pass the threshold

Every run returns all 23 fields correctly.

| Run | Correct | Missed | Wrong | Extra | Accuracy |
|-----|---------|--------|-------|-------|----------|
| 1 | 23 | 0 | 0 | 0 | 100.0% |
| 2 | 23 | 0 | 0 | 0 | 100.0% |
| 3 | 23 | 0 | 0 | 0 | 100.0% |

Mean of the three runs: (100.0 + 100.0 + 100.0) / 3 = **100.0%**. The gate passes. The mean is at least 99% and no run has a wrong value.

With 23 fields, one missed or extra item drops a run to 22 / 23 = 95.7%. The gate takes the mean of three runs, so one problem in one run costs 1/(3N) of the mean, where N is the pooled field count. The gate tolerates that problem only when N is 34 or more (N=34 gives 99.02%, N=33 gives 98.99%). At N=23, the same problem gives a mean of 98.6% and fails.

#### Example 2: runs fail the threshold

- **Run 1:** Casey's school attribute is missing.
- **Run 2:** Casey's date of birth is returned as `2017-09-12`.
- **Run 3:** Casey's school attribute is missing, and Jordan has an extra `dfeId` attribute.

| Run | Correct | Missed | Wrong | Extra | Accuracy |
|-----|---------|--------|-------|-------|----------|
| 1 | 22 | 1 | 0 | 0 | 95.7% (22 / 23) |
| 2 | 22 | 0 | 1 | 0 | 95.7% (22 / 23) |
| 3 | 22 | 1 | 0 | 1 | 91.7% (22 / 24) |

Mean of the three runs: (95.7 + 95.7 + 91.7) / 3 = **94.3%**. The gate fails because the mean is below 99%. The mean check runs first, so the wrong-value check does not run. The failure table still lists the wrong value in run 2, because it reports every problem. A wrong value fails the scenario even when the mean passes.

The problem table for this failure:

| run | sample | field | outcome | expected | actual |
|-----|--------|-------|---------|----------|--------|
| 1 | two-children-parent | children[1].attributes[0] | Missed | school: Hillside Primary School | |
| 2 | two-children-parent | children[1].dateOfBirth | Wrong | 2017-09-21 | 2017-09-12 |
| 3 | two-children-parent | children[1].attributes[0] | Missed | school: Hillside Primary School | |
| 3 | two-children-parent | children[0].attributes[actual 1] | Extra | | dfeId: 1234567 |

### Adding a labelled sample

1. **Write the email.** Create `tests/Ehcp.Specs/data/extraction-samples/<id>.email.json`. Use a short, lowercase, hyphenated id that describes the case, for example `two-children-parent`. Copy the shape of an existing `email.json`:
   ```json
   {
     "mailboxId": "ehcp-team-shared-1",
     "email": {
       "id": "sample-<id>",
       "conversationId": "sample-thread-<nnn>",
       "direction": "inbound",
       "receivedDateTime": "2026-01-14T11:20:00Z",
       "subject": "...",
       "body": "..."
     }
   }
   ```
2. **Write the label.** Create `<id>.expected.json` in the `EmailExtraction` shape defined by `agents/extraction/response-schema.json`: `relevance`, and `children` with `name`, `nhsNumber`, `dateOfBirth`, `relationships` and `attributes`. Leave out confidence bands. Use `null` for values the email does not give, as the existing samples do.
3. **Label from the email, not from the agent.** The expected value is what a correct extraction should return. Do not copy the agent's output into the label without checking it against the email. A label copied from a wrong answer teaches the gate to accept that answer.
4. **Use invented data only.** Samples are committed to the repo. Use fictional names, email addresses and numbers, as the existing samples do.
5. **Check the JSON parses.** In PowerShell: `Get-Content <file> | ConvertFrom-Json`. A parse error stops the whole scenario at the `Given` step.
6. **Run the gate.** Run `rake ai_eval`. Confirm the run summary lists your sample's fields without unexpected misses or wrong values.
7. **Commit both files together** in one pull request.

Only add a sample when its label is settled. If a label is disputed, leave it out and raise it in the pull request.

### Reading a failure

The failure message has two parts:

- **Run summary:** one line per run with accuracy, and counts of wrong, missed and extra items.
- **Problem table:** one row per problem, in the form `run | sample | field | outcome | expected | actual`. The table shows up to 50 rows and then says how many were not shown.

Work out which side is wrong:

- If the agent's answer is wrong, the fix is in `instructions.md` or `response-schema.json`. Make the change in a pull request, run `rake agent:deploy`, then run `rake ai_eval` again.
- If the label is wrong, fix `<id>.expected.json` and explain why in the pull request.
- If the agent is inconsistent (different answers in different runs), check the instructions for the ambiguous case before changing the threshold.

Do not lower the 99% target or allow wrong values to pass to make a failure go away.

## Troubleshooting

| Symptom | Cause and fix |
|---------|---------------|
| `Sign in with az login` from deploy | No Azure CLI session. Run `az login`. |
| `Set Processing__Extraction__Foundry__ApiKey` | The API key is not set in this shell. Set it, then rerun the rake task. |
| `401` from Foundry with `api-key` | The key is wrong, revoked, or belongs to another resource. Check the key in the Foundry portal for the project endpoint. |
| `Set Processing__Extraction__Foundry__ProjectEndpoint` | Specs run without `rake integration` or `rake ai_eval`. Use one of the rake tasks. |
| `Processing:Extraction:Mode must be 'mock' or 'foundry'` at startup | Invalid value in configuration or environment. Remove it or set one of the two valid values. |
| Foundry extraction output with unknown properties | The agent departed from the schema. Check the latest agent version and `instructions.md`. |
| Confidence band differs from both accepted values | Update the expected file or the comparison helper. Do not loosen the schema. |
| Deployed change has no effect | Run `rake agent:deploy` again. Confirm the version number in the output. |
| `Extraction accuracy X% is below the 99% target` | The mean across runs is under target. Read the run summary and problem table, then follow [Reading a failure](#reading-a-failure). |
| `N wrong value(s) extracted` | A field was returned with a value that differs from the label. Fix the agent or the label. Never loosen the gate. |
| Accuracy `Given` step fails with no samples | No `*.expected.json` files in `extraction-samples/`. Check the folder path and file names. |
| Accuracy `Given` step fails on a sample | Missing `<id>.email.json` for an `<id>.expected.json`, or invalid JSON in either file. Fix the pair. |
| Accuracy scenario fails with the Foundry endpoint message | Run through `rake ai_eval`, which sets the endpoint. |
| Passing scorer tests but failing gate | The scorer logic is correct. The problem is in the agent output or the labels. Read the problem table. |

## Changing the agent

1. Edit `instructions.md` or `response-schema.json` in a branch.
2. Update the matching labelled sample if the expected behaviour changed.
3. Keep `response-schema.json` in step with the `EmailExtraction` record. The adapter rejects unknown properties, so a mismatch shows up as a failing evaluation.
4. Open a pull request. After merge, run `rake agent:deploy`.
5. Run `rake integration` and `rake ai_eval`, and confirm every scenario passes: the real extraction scenario and the accuracy gate.
