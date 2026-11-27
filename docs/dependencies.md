# Email processing architecture

The application API and the queue-triggered Processing Function share Cosmos
configuration and containers. The Function runs Graph retrieval, extraction,
matching and persistence through constructor-injected Core contracts.

| Project | References / responsibility |
| --- | --- |
| Core | Models and service contracts; no infrastructure frameworks |
| Application | Core; processing orchestration and matching policy |
| Infrastructure | Core; Cosmos, Graph, extraction HTTP and fixture adapters |
| Processing | Application, Infrastructure; Azure Functions queue host |
| Api | Core, Infrastructure; existing application endpoints |

Both hosts call AddEhcpInfrastructure. The Function also calls AddEhcpProcessing
and AddEhcpProcessingAdapters. CosmosClient is singleton; document stores,
matching, processor and fixture services use invocation/request scopes. Live
HTTP adapters use HttpClientFactory. Application does not reference either
host or Infrastructure.

## Processing and retry

Queue JSON contains mailboxId, emailId and graphMessageId. emailId is the
Cosmos-safe application key; graphMessageId is the original Graph ID and is
URL-escaped for retrieval. Do not reuse an emailId for a different message.

The processor reads or creates the email, saves Processing, retrieves Graph,
extracts and validates all children, runs matching, reassesses pending emails for
cases created by this email, then saves Processed.
Email status and child status are separate: a Processed email can contain a
PendingMatch child. Existing email JSON without status defaults to Unprocessed.
Failures save Failed and propagate to the queue runtime. Cancellation propagates.
After five failed deliveries the runtime moves the message to the -poison queue.

ETags protect replacements. Deterministic case keys and communication
deduplication by emailId make retries converge after a partial write. Already
Processed emails skip repeat deliveries. Case and email writes are not atomic:
a case can contain the communication before the final email write succeeds.
Retry the original payload to complete it. Queue delivery is at least once.

### Pending-email reassessment

A newly created case triggers a mailbox-scoped lookup using the information it
received from the triggering email. Alternative evidence is combined with OR:
normalized strong identifiers, DOB, compatible names, relationship names/emails,
and scored descriptive attributes (address, GP, parent needs and siblings). A
conservative name prefix includes initials and shortened names; the application,
not the query, decides the score and whether corroboration is sufficient. School
alone is not lookup evidence. Queries return candidate IDs in pages, never an
unfiltered mailbox scan. No case creation means no reassessment.

Only Processed emails containing a relevant PendingMatch child are candidates.
Conversation IDs and received timestamps do not restrict discovery: an email
already stored can have a later received timestamp than the triggering email.
Each pending child is evaluated against the new case only. Existing folded or
conflicting children and discarded/in-flight emails remain unchanged. Successful
folds clear possible matches; insufficient positive evidence adds or refreshes
the new case's scored candidate without recalculating other cases' scores.
Contradictory historical evidence is logged and left unchanged until its conflict
workflow is specified.

Historical folds reuse the normal fact-history merge. Their stored ID, direction
and timestamp become communication metadata; unavailable subject and summary
remain null, with no Graph retrieval or repeat extraction. Email replacement uses
the normal TTL calculation, retaining the whole email when any child folds.

Case creation stores an internal creationEmailId, omitted from public JSON. This
provenance makes a retry resume reassessment even when ordinary matching now
finds the already-created case. Reassessment finishes before the triggering email
becomes Processed. ETag conflicts reload both records and retry at most five
times; storage failures and cancellation propagate to the existing queue runtime.
Case-before-email writes remain non-atomic, as in normal matching: replay
deduplicates communications and facts, and fresh reads preserve children already
resolved by another worker. This does not provide a cross-document transaction.

## Initial matching policy

The diagram does not specify matching/creation rules. MatchingService isolates
this explicit initial policy:

* Search only the selected mailbox's cases.
* Require an NHS number, external Synergy case reference, DfE ID or Mosaic ID
  before searching. Find candidates by these identifiers or exact name plus DOB.
  Text identity comparisons trim outer whitespace and ignore case; no fuzzy matching.
* Multiple candidates, conflicting values for one identifier, or contradictory
  NHS number, Synergy reference, DfE ID, Mosaic ID or DOB,
  produce Conflict with possibleCaseMatches.
* A unique noncontradictory candidate is Folded.
* With no candidate, a name plus a strong identifier creates a case and folds the email.
  Otherwise the child remains PendingMatch.
* Preserve existing facts, fill missing identifiers, and append novel relationships
  and attributes with sourceEmailId. AI output cannot grant officer-confirmed userStatus.

### Identifier definitions

`StrongIdentifiers.Definitions` is the shared, read-only catalogue of supported
`IdentifierType` values, storage mappings, conflict labels and identity prefixes.
Lookup, scoring, contradiction checks and case-ID generation enumerate this
catalogue. Identifier values are trimmed, case-normalized, deduplicated and sorted;
multiple distinct values of one strong identifier type still require conflict review.

The explicit order is NHS, Synergy, DfE, then Mosaic. This order and the identity
prefixes are part of the deterministic case-ID contract and must remain stable.
Existing JSON property names are unchanged. Add attribute-backed identifier types
to the enum and catalogue; root-backed identifiers also need an extraction mapping.
Descriptive facts such as school, address and GP are not strong identifiers.

### Folding and fact history

Folding preserves the case name and populated root identifiers, while filling
missing identifiers as before. Different attribute values are appended, not
replaced or discarded based on the source email's age. A relationship with changed
contact information is retained alongside the original version. Omitted optional
contact fields do not create another version when the supplied information is
already represented by an existing relationship.

Repeated facts retain their original confidence, user status and source email.
New facts retain extraction confidence, receive the incoming sourceEmailId and
cannot claim officer confirmation. Existing entries keep their order; new entries
are appended in extraction order. Communications remain deduplicated by emailId
and sorted newest-first; their timestamps date the associated facts. Retrying a
merge does not duplicate facts or relationship versions.

This is a deterministic initial policy, not an asserted statutory EHCP rule.

## Adapter selection

Processing:Graph:Mode and Processing:Extraction:Mode independently select Live
or Mock. MockGraphAPIService and MockEhcpExtractionService verify the mailbox
and message identity in their fixture files. Matching and Cosmos remain real.
Mock mode requires Development and an existing absolute DataPath.

Set environment variables before starting the host. Changing the environment
of a spec process does not reconfigure an already running Function.

See [processing/README.md](processing/README.md) for setup and live contracts.
