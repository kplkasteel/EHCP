# EHCP Assistant
Simple React/TypeScript/Vite email-results list and Outlook task pane.

## Run standalone (Windows PowerShell)
Requires Node.js 22+ and running EHCP API / seeded Cosmos emulator.

```powershell
Copy-Item .env.example .env.local
npm install
npm run dev
```
Open http://localhost:5173, enter the stored EHCP email ID and click **Click**. API calls are proxied by Vite to http://localhost:5100 (configurable), avoiding local browser CORS issues. Start the existing EHCP environment with `rake up` from its repository; run the API alone only if Cosmos is already available and configured. No processing is triggered by lookup.

Try `spec-email-002` or `scenario-5-fuzzy-name-possible-matches` if present in the selected mailbox. Specs can delete or replace fixtures, so verify they actually exist; use synthetic data only. Change `VITE_MAILBOX_ID` to select a different mailbox, and restart Vite. Never expose the anonymous EHCP API or this harness publicly. Do not use real pupil data until authentication, authorization, and privacy controls are implemented.

## Process specification emails locally

The **Specification email** dropdown and **Process example** button run the normal flow:

`spec Graph/extraction inputs -> mock services -> Azurite queue -> Ehcp.Processing -> extraction adapter -> matching service -> Cosmos -> GET email -> results list`

No `expected-result` files are loaded. The Graph email body and extraction inputs come from `tests/Ehcp.Specs/data`. Only Graph and extraction responses are mocked, as in the specs; processing, matching, persistence and API reads are real. No cases are seeded, reset or deleted by the assistant. Matching uses the cases currently in the configured database, so results can differ from spec expectations and later runs can match cases created by earlier runs.

1. Start the trusted Cosmos emulator. `rake up` starts Azurite if it is not already running. Use a dedicated synthetic sandbox, not a database with real pupil data. In a repository-root PowerShell terminal, start the normal hosts:

   ```powershell
   $env:Cosmos__Database = 'ehcp-assistant-local'
   $env:ProcessingQueueName = 'ehcp-assistant-processing'
   rake up
   ```

	  This starts the API on 5100, mock Graph on 7101, mock extraction on 7102 and the processing worker on 7071 from their compiled output. The API and worker must use the same Cosmos configuration. Configure the emulator key using the existing backend setup if not using its default local key. Do not run specs concurrently against these ports/hosts.

2. In the assistant's `.env.local`, set `EHCP_ENABLE_SPEC_PROCESSING=true` and `ProcessingQueueName=ehcp-assistant-processing`. Keep the API/mock targets on their local ports and `AzureWebJobsStorage=UseDevelopmentStorage=true`. Run `npm install` after updating dependencies, then `npm run dev`. Restart Vite after changing settings.
3. Select an email and click **Process example**. Each click creates unique email and Graph identifiers, seeds the input mocks, and sends a base64-encoded `ProcessEmailMessage` to the configured queue. The page polls the existing email GET endpoint for up to 60 seconds and displays the actual stored result in the existing list. The generated email ID remains in the textbox for later lookup. A failed or timed-out run is reported explicitly; a timeout or closing the page does not cancel queued processing. Check the existing ID instead of resubmitting.

The enqueue bridge runs only in the Vite development server, is opt-in and accepts only same-origin local requests. Queue access stays server-side and is restricted to local Azurite. Input fixtures and enqueue UI are excluded from production assets; the read-only backend API and Outlook integration remain unchanged. Graph/extraction mocks retain seeds by message ID until their hosts restart so concurrent runs and retries do not overwrite each other's inputs.

## Contract
Checked against main: https://github.com/kplkasteel/EHCP/blob/main/src/Ehcp.ApiFunctions/RecordFunctions.cs and https://github.com/kplkasteel/EHCP/blob/main/src/Ehcp.Core/Documents.cs . GET `/api/mailboxes/{mailboxId}/emails/{emailId}` returns EmailDocument, not the original Graph email body. Case IDs and candidate scores are displayed but full case retrieval is deliberately deferred. Raw response is expandable, not persisted or logged. Production hosting must route `/api` to an authenticated backend; Vite proxy is development only.

## Office integration scaffold
`index.html` intentionally omits Office.js; `taskpane.html` loads it from Microsoft. The shared React application detects Office, waits for onReady, reads itemId, converts to REST v2 ID, subscribes to ItemChanged and removes its handler on disposal. If no host is detected it uses the test harness. Outlook mode does not display the test textbox. The current backend explicitly distinguishes `GraphMessageId` from the Cosmos-safe `EmailId` (see https://github.com/kplkasteel/EHCP/blob/main/src/Ehcp.Core/Processing.cs ). No verified mapping is available; Outlook displays the captured identifier but does not send an unverified key to the API. Mailbox mapping also needs agreement before live use.

## Smoke test (procedure, not executed)
1. Run standalone as above, enter a known stored ID: expect record and status. Try missing ID: expect controlled not-found message. Try invalid ID: expect validation. Stop API: expect controlled error. Reopen browser: no previous record retained.
2. For Outlook test only, set `EHCP_HTTPS=true` in .env.local, restart Vite and ensure browser trusts the development certificate (replace with organisation-approved trusted certificate if needed). Verify https://localhost:5173/taskpane.html loads. For remote tenant hosting, deploy both HTML entry points and assets behind HTTPS, and replace every localhost origin in manifest.xml with approved host. Localhost is only for local sideload.
3. Validate manifest with `npx office-addin-manifest validate manifest.xml` (requires npm access). In agreed Outlook Web tenant, use its custom-add-in installation/sideload flow (for example https://aka.ms/olksideload), upload manifest.xml if permitted. Tenant policy may require admin deployment. Open a received message, select EHCP Assistant in Apps; expect pane within Outlook. Verify identifier or a controlled no-selection/error message. Close and reopen pane; expect current selection. Change email with pane open if supported by host; expect new context, never stale record. Pinning support is not configured in this initial manifest; if Outlook closes pane on selection change, reopen it. Record tenant, browser, date, actual outcomes and screenshots using synthetic data. No claim of successful installation until performed.

## Verification
`npm test` checks API routes, fixture-to-queue wiring, local-only safeguards, submission failures, polling, cancellation and timeout behavior using Node's built-in runner. `npm run build` type-checks and builds both entry points. The optional end-to-end test in `tests/processing.test.mjs` requires `EHCP_ASSISTANT_INTEGRATION=true` and API/worker hosts configured with the same isolated `ehcp-assistant-verify-*` Cosmos database and queue. It submits all four examples through the real local stack and verifies stored emails and case communications. Outlook tenant behavior must still be verified manually.
