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

## Contract
Checked against main: https://github.com/kplkasteel/EHCP/blob/main/src/Ehcp.ApiFunctions/RecordFunctions.cs and https://github.com/kplkasteel/EHCP/blob/main/src/Ehcp.Core/Documents.cs . GET `/api/mailboxes/{mailboxId}/emails/{emailId}` returns EmailDocument, not the original Graph email body. Case IDs and candidate scores are displayed but full case retrieval is deliberately deferred. Raw response is expandable, not persisted or logged. Production hosting must route `/api` to an authenticated backend; Vite proxy is development only.

## Office integration scaffold
`index.html` intentionally omits Office.js; `taskpane.html` loads it from Microsoft. The shared React application detects Office, waits for onReady, reads itemId, converts to REST v2 ID, subscribes to ItemChanged and removes its handler on disposal. If no host is detected it uses the test harness. Outlook mode does not display the test textbox. The current backend explicitly distinguishes `GraphMessageId` from the Cosmos-safe `EmailId` (see https://github.com/kplkasteel/EHCP/blob/main/src/Ehcp.Core/Processing.cs ). No verified mapping is available; Outlook displays the captured identifier but does not send an unverified key to the API. Mailbox mapping also needs agreement before live use.

After ten seconds without Office readiness, the pane shows a waiting message. A later `onReady` still reads the current selection and registers `ItemChanged`; only disposing the pane cancels initialization and selection tracking.

## Smoke test (procedure, not executed)
1. Run standalone as above, enter a known stored ID: expect record and status. Try missing ID: expect controlled not-found message. Try invalid ID: expect validation. Stop API: expect controlled error. Reopen browser: no previous record retained.
2. For Outlook test only, set `EHCP_HTTPS=true` in .env.local, restart Vite and ensure browser trusts the development certificate (replace with organisation-approved trusted certificate if needed). Verify https://localhost:5173/taskpane.html loads. For remote tenant hosting, deploy both HTML entry points and assets behind HTTPS, and replace every localhost origin in manifest.xml with approved host. Localhost is only for local sideload.
3. Validate manifest with `npx office-addin-manifest validate manifest.xml` (requires npm access). In agreed Outlook Web tenant, use its custom-add-in installation/sideload flow (for example https://aka.ms/olksideload), upload manifest.xml if permitted. Tenant policy may require admin deployment. Open a received message, select EHCP Assistant in Apps; expect pane within Outlook. Verify identifier or a controlled no-selection/error message. Close and reopen pane; expect current selection. Change email with pane open if supported by host; expect new context, never stale record. Pinning support is not configured in this initial manifest; if Outlook closes pane on selection change, reopen it. Record tenant, browser, date, actual outcomes and screenshots using synthetic data. No claim of successful installation until performed.

## Verification
`npm test` checks API lookup and Office selection tracking, including late readiness after timeout and cleanup, using Node's built-in runner. `npm run build` type-checks and builds both entry points. The unused Vite-template ESLint configuration has been removed; no lint command is configured. Outlook tenant behavior must still be verified manually.
