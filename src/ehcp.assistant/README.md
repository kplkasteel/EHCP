# EHCP Assistant
Shared React/TypeScript/Vite standalone test harness and Outlook task pane.

## Run the US-0012 synthetic end-to-end demo (Windows PowerShell)

Use a local Cosmos emulator, Azurite, .NET SDK, Azure Functions Core Tools, Ruby/Rake and Node. **Do not run this against a live mailbox or production storage.** Stop any previous local EHCP hosts first. Use the existing local emulator database and processing queue. Do not run this demonstration concurrently with the Specs: they share local storage, and the Specs may clear fixture data. The test utility is not deployed.

From the repository root in one PowerShell window:

```powershell
rake up
```

Use the original rake up defaults (database ehcp-team-shared-1, queue ehcp-processing). If you previously set the separate demo environment variables, remove those overrides before starting. The original Rake startup and test tasks are unchanged. The existing rake configuration initializes the local containers and starts API (5100), Mock Graph (7101), Mock Extraction (7102), processing and Azurite. In another window:

```powershell
cd src/ehcp.assistant
Copy-Item .env.example .env.local
# Edit .env.local: VITE_EHCP_DEMO=true
npm ci
npm run dev
```

Open http://localhost:5173 and paste one of the four supplied IDs (defined in src/demo.mjs), then click **Click**. For Outlook sideload, additionally set EHCP_HTTPS=true and trust the local dev certificate, then use manifest.xml and the same running Vite app. The Outlook task pane automatically loads a mapped demo email when it is selected. Unknown Outlook IDs still report that application-key mapping is not configured.

| ID ending | Reused Specs example | Expected |
| --- | --- | --- |
| dvK-AAA= | spec-f-different-name-different-dob | zero |
| dvK_AAA= | spec-f-fuzzy-name-only | one |
| dvK9AAA= | spec-s-competing-ids | multiple (Conflict) |
| dvK8AAA= | scenario-12-multi-child | grouped children, including Folded, PendingMatch and Conflict |

For the first lookup of a missing or Unprocessed demo ID, the local Vite-only middleware uses the same input datasets as GetEmail.feature. It creates the Unprocessed email and baseline cases through the existing CosmosDocumentStore, seeds the existing mock Graph and extraction endpoints, then enqueues the existing ProcessEmailMessage contract. The opt-in helper builds once when Vite starts; selecting an email runs the compiled helper without rebuilding. No expected-result fixture is used. The actual processing function calls Graph, extraction, matching and Cosmos; the UI polls the real GetEmail API. Case details use only GET Case. Existing terminal records are reused. The utility uses the existing local Cosmos emulator defaults, ehcp-team-shared-1 database, ehcp-processing queue, and default mock ports. It creates the existing queue if needed when submitting a fixture. It never replaces existing case documents. Matching may update case data as part of normal processing. Existing case fixtures with overlapping identifiers can affect candidate results; use a clean synthetic local test environment. Do not delete the shared database or queue to reset the demo. The server process deduplicates submitted demo IDs until restarted.

## Normal standalone and Outlook modes
Set VITE_EHCP_DEMO=false to use read-only lookups against the configured API. Any valid EHCP application ID can be entered in standalone mode; known Outlook demo IDs can retrieve already-processed records. The test textbox never appears in Outlook. Vite proxies /api to EHCP_API_TARGET (default http://localhost:5100). The static deployment does not contain the dev middleware or start processing; it needs the existing API routed to /api and the four records preprocessed locally or in an approved test environment. Production Graph-to-application-ID mapping and authentication remain separate work. Never expose the anonymous API publicly or use real pupil data.

## Contract and verification
GET /api/mailboxes/{mailboxId}/emails/{emailId} returns EmailDocument; GET /api/mailboxes/{mailboxId}/cases/{entityId} returns CaseDocument. Candidates are grouped by extracted child, in API order, showing the existing ID, confidence and score if present. No score is calculated; opening a candidate does not change matching or case data. Back restores the list; changing email cancels previous requests. Case relationships, attributes and communications show only returned information.

Run npm test and npm run build. Then smoke-test all four IDs from the standalone UI and the Outlook task pane with the local environment running. Verify opening/back navigation and the empty state, plus selection changes while requests are in flight. Existing backend Specs remain unchanged; run rake go separately on the normal test database. Outlook host installation and actual processing need to be verified in the local environment.
