# US-0011 (5103): Create and load a basic Email AI Assistant add-in in Outlook Web.
# Subtasks: 5104 React site, 5105 manifest, 5106 deploy to sandbox, 5107 smoke test,
#           5173 detect Office integration, 5175 component diagram (review only).
#
# The app is src/ehcp.assistant (Vite, http://localhost:5173):
#   index.html     standalone test harness (no office.js)
#   taskpane.html  Outlook task pane (loads office.js)
#
# Status (3 Dec): the 20 @automate scenarios have step code (steps/us-0011.steps.ts) and pass in
# Chrome and Edge against the hosted app, so this feature is no longer @wip and they run in a normal run.
#
#   @manual    needs real Outlook Web; part of the 5107 smoke test checklist, never automated here.
#              A normal run skips them (see grepInvert in playwright.config.ts).
#   @automate  automated with Playwright (standalone page, fake API responses, fake office.js)
#   @wip       add to a single scenario if it stops being ready; a normal run skips it
#
# "TBC" marks an expected result that depends on an open question to the devs or the BA.
# Hosting (3 Dec): DevOps hosted the app by hand as an Azure Static Web App,
# https://proud-mud-0cbdc6903.3.azurestaticapps.net. The team shared manifest.azure.xml, which
# points at it; the manifest.xml in the repo still points at https://localhost:5173 (local sideload).
# The manual Outlook tests run in the new Outlook on the web with the hosted manifest. No certificate is needed.
# Scope (Patrick, 3 Dec): the add-in loads in Outlook and the pane opens, closes and pins.
# It does not fetch EHCP data inside Outlook yet; that is the next user story.
# Unit tests U1 to U5 (Office detection) belong in the React app and are not listed here.

@US-0011
Feature: Email AI Assistant add-in shell in Outlook Web
  As a User, I want to open a basic Email AI Assistant pane while viewing an email in Outlook Web,
  so that I can access the assistant alongside my correspondence.

  Rule: Manifest (5105, AC1)

    @manual
    Scenario: M1 Manifest passes the Office manifest validator
      Given the add-in manifest from the repo
      When the Office add-in manifest validator is run on it
      Then the validator reports no errors

    @manual
    Scenario: M2 Every URL in the manifest uses https and opens
      Given the add-in manifest from the repo
      When each URL in the manifest is opened in a browser
      Then every URL uses https
      And every URL loads without a 404

    @manual
    Scenario: M3 Add-in installs in Outlook Web as a custom add-in
      Given I am signed in to Outlook Web in the test environment
      When I upload the manifest as a custom add-in
      And I open an email
      Then the add-in installs without an error
      And the "EHCP Assistant" button is shown in the "EHCP" group on the email

    @manual
    Scenario: M4 Manifest is in source control and saved as a pipeline artefact
      Given the latest pipeline run for the branch
      Then the manifest is in the repo
      And the manifest is in the pipeline artefacts
      # src/ehcp.assistant/manifest.azure.xml is in the repo since 95ffea9. TBC: whether the pipeline publishes it

    @manual
    Scenario: M5 Manifest points at the dev sandbox, not localhost
      Given the add-in manifest from the repo
      Then its source location URLs point at the dev sandbox address
      # src/ehcp.assistant/manifest.azure.xml (in the repo since 95ffea9) points at the hosted Static Web App;
      # manifest.xml stays on https://localhost:5173 for local sideloading.

  Rule: Deploy to sandbox (5106)
    # The hosted address comes from UI_BASE_URL (for example https://proud-mud-0cbdc6903.3.azurestaticapps.net).
    # D3 needs a redeploy; deployment is by hand today, not through the pipeline.

    @automate
    Scenario: D1 Hosted app opened directly loads in standalone mode
      When I open the hosted add-in address in a normal browser tab
      Then the title "EHCP Assistant" is shown
      And the mode label "Standalone test harness" is shown
      And the "Email ID" box and the "Click" button are shown
      # TBC: Jamie named the product "Email AI Assistant"; the app shows "EHCP Assistant", which this checks until it's decided

    @automate
    Scenario: D4 Hosted app has no developer-only controls
      When I open the hosted add-in address in a normal browser tab
      Then the "Specification email" list is not shown
      And the "Process example" button is not shown
      # Process example only runs in the Vite dev server and must not reach a hosted build

    @manual
    Scenario: D2 Hosted pane loads inside Outlook Web
      Given the add-in is installed in Outlook Web
      When I open an email and open the add-in
      Then the pane loads from the hosted address

    @manual
    Scenario: D3 New version shows after a redeploy
      Given the add-in is open and I note its version or a visible change
      When the app is redeployed
      And I close and reopen the pane
      Then the new version is shown, not a cached old one

  Rule: Inside Outlook (AC2, AC3, AC4, 5104, 5173)

    @manual
    Scenario: O1 Pane opens inside Outlook and stays on the email
      Given the add-in is installed in Outlook Web
      When I open an email and open the add-in
      Then the task pane opens next to the email
      And Outlook does not navigate away from the email

    @manual
    Scenario: O2 Pane shows the title Email AI Assistant
      Given the add-in is open on an email
      Then the title "Email AI Assistant" is shown
      And the mode label "Outlook task pane" is shown
      # TBC: the app shows "EHCP Assistant"; Jamie named the product "Email AI Assistant"

    @manual
    Scenario: O3 Email id shows under the title and matches the selected email
      Given the add-in is open on an email
      Then the Outlook REST id of the selected email is shown under "Selected email"
      And the message "Graph identifier obtained. EHCP application-key mapping is not yet configured." is shown
      And no email record lookup is made
      # The Outlook id is not our API email id; the mapping is not built yet

    @manual
    Scenario: O4 Switching email with the pinned pane open never shows the old email id
      Given the add-in is open and pinned on email A
      When I select email B without closing the pane
      Then the pane stays open and shows the id of email B
      And the id of email A is never shown for email B
      # The manifest supports pinning (SupportsPinning true, from 66dd5d3).
      # In the new Outlook on the web the Apps pane has no pin button and stays open on its own.
      # 3 Dec (hosted build): in the new Outlook on the web with a personal outlook.com account, the pane stayed open
      # but kept email A's id; closing and reopening showed the right id. Patrick could not reproduce it and confirms
      # it works for him, so it is noted, not failed. Retest in the next story, when the pane loads data for the email.
      # 4 Dec (hosted build with 3c0abf7, also in a clean InPrivate window): still seen, so the Office timing fix in
      # 3c0abf7 was not the cause. Passed by decision for US-0011; if it is seen again in a later story, raise it as a bug.

    @manual
    Scenario: O10 Pin and unpin the pane in classic Outlook
      Given the add-in is open on an email in classic Outlook for Windows
      When I pin the pane
      And I open a different email
      Then the pane stays open and shows the id of the new email
      When I unpin the pane
      And I open a different email
      Then Outlook closes the pane or keeps it open without an error
      # The new Outlook on the web has no pin button, only "Expand/Collapse App pane" (covered by O4 and O8).
      # TBC: whether classic Outlook is in scope; a personal test account can't be added to classic Outlook on a work laptop

    @manual
    Scenario: O5 Close and reopen on the same email loads again
      Given the add-in is open on an email
      When I close the pane
      And I open the add-in again on the same email
      Then the pane loads again with the same email id

    @manual
    Scenario: O6 Reopen on a different email shows the new id
      Given the add-in was open on email A and has been closed
      When I open email B and open the add-in
      Then the id of email B is shown

    @manual
    Scenario: O7 No email selected shows a clear controlled message
      Given the add-in is open on an email
      When the open email is deleted or moved so nothing is selected
      Then the message "No email selected. Open an email to continue." is shown
      And no error or blank pane is shown
      # 3 Dec (hosted build): same observation as O4. After the open email was deleted, and in an empty Drafts
      # folder, the pane kept showing the deleted email's id. Patrick could not reproduce it and confirms it works
      # for him, so it is noted, not failed. 4 Dec: passed by decision together with O4 (see the O4 note);
      # if it is seen again in a later story, raise it as a bug.

    @manual
    Scenario: O8 Layout has room for the case view and possible-match list
      Given the add-in is open on an email
      When I resize the pane narrower and wider
      Then the layout stays usable with nothing overlapping or cut off

    @manual
    Scenario: O9 Browser refresh with the pane open recovers
      Given the add-in is open on an email
      When I refresh the browser
      Then Outlook and the pane recover without an error

  Rule: Standalone mode (5173, technical AC1 and AC2)

    @automate
    Scenario: S1 Outside Outlook the email id box and Click button show
      When I open the app in a browser without Office
      Then the mode label "Standalone test harness" is shown
      And the "Email ID" box and the "Click" button are shown
      And the mailbox in use is shown

    @automate
    Scenario: S2 A valid email id is looked up on Click
      Given the app is open in standalone mode
      And the API returns an email record for "spec-email-002"
      When I enter "spec-email-002" in the "Email ID" box
      And I press the "Click" button
      Then the email record is shown with its status, id, conversation, direction and received date

    @automate
    Scenario: S3 Pressing Enter in the email id box does the same as Click
      Given the app is open in standalone mode
      And the API returns an email record for "spec-email-002"
      When I enter "spec-email-002" in the "Email ID" box
      And I press Enter
      Then the email record is shown with its status, id, conversation, direction and received date

    @automate
    Scenario: S4 Standalone box never shows when running in Outlook
      Given the task pane page is loaded with a fake Office that reports an Outlook host and a selected email
      Then the mode label "Outlook task pane" is shown
      And the "Email ID" box and the "Click" button are not shown
      And the REST id of the selected email is shown under "Selected email"

  Rule: Negative and edge cases

    @automate
    Scenario: N1 Click is disabled while the email id box is empty or only spaces
      Given the app is open in standalone mode
      When I leave the "Email ID" box empty
      Then the "Click" button is disabled
      When I enter only spaces in the "Email ID" box
      Then the "Click" button is disabled

    @automate
    Scenario Outline: <id> Unusual input in the email id box is handled safely
      Given the app is open in standalone mode
      When I enter <input> in the "Email ID" box
      And I press the "Click" button
      Then <expected>

      Examples:
        | id  | input                             | expected                                                                                              |
        | N2a | an id containing + and =          | the lookup is sent with the id URL-encoded                                                            |
        | N2b | an id containing / or ? or \ or # | the message "Enter a valid EHCP email ID (Cosmos-safe application key)." is shown and nothing is sent |
        | N2c | a 513-character id                | the message "Enter a valid EHCP email ID (Cosmos-safe application key)." is shown and nothing is sent |
        | N3  | <script>alert(1)</script>         | it is shown as plain text and no script runs                                                          |

    @automate
    Scenario: N4 office.js fails to load on the task pane page
      Given the office.js address is blocked
      When I open the task pane page
      Then the mode label "Standalone test harness" is shown
      And the page is never blank

    @manual
    Scenario: N5 Hosted site down or wrong address in the manifest
      Given the manifest points at a wrong address or the site is stopped
      When I open the add-in in Outlook Web
      Then Outlook shows its own error
      And I record what the user sees

    @manual
    Scenario: N6 Meeting invite or calendar item
      Given a meeting invite is selected in Outlook Web
      When I open the add-in if its button is shown
      Then nothing crashes
      # TBC: whether the add-in should show for meeting invites (the manifest rule is read-mode messages)

    @manual
    Scenario: N7 Compose and reply mode
      Given I start a new email or a reply in Outlook Web
      Then the add-in button is not shown
      # The manifest only activates in read mode (FormType Read)

    @manual
    Scenario: N8 Remove and reinstall the add-in
      Given the add-in is installed in Outlook Web
      When I remove the add-in
      And I upload the manifest again
      And I open an email
      Then the add-in works again
      And there are no duplicate add-in buttons

    @automate
    Scenario: N9 No unhandled errors in the browser console
      Given the browser console is being watched
      When the standalone scenarios are run
      Then there are no unhandled errors or failed requests

    @automate
    Scenario: N10 Same results in Chrome and Edge
      When the automated scenarios are run in Chrome and in Edge
      Then the results are the same in both
      # TBC: which browsers are in scope

    @automate
    Scenario Outline: <id> API problem shows a clear message
      Given the app is open in standalone mode
      And the API answers the email lookup with <response>
      When I enter "spec-email-002" in the "Email ID" box
      And I press the "Click" button
      Then the message "<message>" is shown
      And no email record is shown

      Examples:
        | id   | response                          | message                                      |
        | N11a | 404 not found                     | No email record found in this mailbox.       |
        | N11b | 400 bad request                   | Invalid email identifier.                    |
        | N11c | 503 unavailable                   | Document storage is temporarily unavailable. |
        | N11d | 500 server error                  | Email lookup failed (HTTP 500).              |
        | N11e | 200 with an unexpected body shape | Unexpected email response from EHCP API.     |

    @automate
    Scenario: N12 Office never becomes ready
      Given the task pane page is loaded with a fake Office that never becomes ready
      When 10 seconds pass
      Then the message "Office initialization timed out. Still waiting for Office to become ready." is shown
      # Wording changed in 3c0abf7 (was "Office initialization timed out. Reopen the pane.")

    @automate
    Scenario: N13 Pane follows an email change and an empty selection
      Given the task pane page is loaded with a fake Office that reports an Outlook host and a selected email
      Then the REST id of the selected email is shown under "Selected email"
      When the user selects another email in Outlook
      Then the REST id of the new email is shown under "Selected email"
      And the id of the first email is not shown
      When the user leaves no email selected in Outlook
      Then "No email selected. Open an email to continue." is shown under "Selected email"
      # Automated version of O4 and O7, using a fake Office

    @automate
    Scenario: N14 Office ready after the timeout still follows email changes
      Given the task pane page is loaded with a fake Office that becomes ready only when told
      When 10 seconds pass
      Then the message "Office initialization timed out. Still waiting for Office to become ready." is shown
      When Office becomes ready
      Then the timeout message is no longer shown
      And the REST id of the selected email is shown under "Selected email"
      When the user selects another email in Outlook
      Then the REST id of the new email is shown under "Selected email"
      # The case fixed in 3c0abf7. It did not change what O4 and O7 saw in real Outlook (retested 4 Dec)
