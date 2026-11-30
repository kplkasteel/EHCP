# US-0011 (5103): Create and load a basic Email AI Assistant add-in in Outlook Web.
# Subtasks: 5104 React site, 5105 manifest, 5106 deploy to sandbox, 5107 smoke test,
#           5173 detect Office integration, 5175 component diagram (review only).
#
# Status: test plan only. The add-in is not built yet, so:
#   @wip    (on the Feature) the normal run and the pipeline skip every scenario (see grepInvert in playwright.config.ts)
#   A scenario whose steps have no code yet FAILS if run on purpose (never a false pass).
# When a scenario is automated and passing, move it to a feature without @wip, or tag the others @wip one by one.
#
#   @manual    needs real Outlook Web; part of the 5107 smoke test checklist, never automated here
#   @automate  to be automated with Playwright once the app exists
#
# "TBC" marks an expected result that depends on an open question to the devs or the BA.
# Unit tests U1 to U5 (Office detection) belong in the React app and are not listed here.

@US-0011 @wip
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
      And the add-in button is shown on the email

    @manual
    Scenario: M4 Manifest is in source control and saved as a pipeline artefact
      Given the latest pipeline run for the branch
      Then the manifest is in the repo
      And the manifest is in the pipeline artefacts

    @manual
    Scenario: M5 Manifest points at the dev sandbox, not localhost
      Given the add-in manifest from the repo
      Then its source location URLs point at the dev sandbox address

  Rule: Deploy to sandbox (5106)

    @automate
    Scenario: D1 Hosted app opened directly loads in standalone mode
      When I open the hosted add-in address in a normal browser tab
      Then the title "Email AI Assistant" is shown
      And the email id box and the "click" button are shown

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

    @manual
    Scenario: O3 Email id shows under the title and matches the selected email
      Given the add-in is open on an email
      Then the id of the selected email is shown under the title
      # TBC: which id format is shown, the Outlook id or our API id

    @manual
    Scenario: O4 Switching email with the pane open updates the email id
      Given the add-in is open on email A
      When I select email B without closing the pane
      Then the id of email B is shown
      # TBC: if pinning is not supported, the pane closes or reloads cleanly instead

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
      Then a clear message is shown
      And no error or blank pane is shown
      # TBC: exact wording of the message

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
    Scenario: S1 Outside Outlook the email id box and click button show
      When I open the app in a browser without Office
      Then the email id box and the "click" button are shown

    @automate
    Scenario: S2 A valid email id is accepted on click
      Given the app is open in standalone mode
      When I enter a valid email id
      And I press the "click" button
      Then the email id is accepted and shown with mock data

    @automate
    Scenario: S3 Pressing Enter in the email id box
      Given the app is open in standalone mode
      When I enter a valid email id
      And I press Enter
      Then the email id is accepted and shown with mock data
      # TBC: whether Enter should work the same as the click button

    @automate
    Scenario: S4 Standalone box never shows when running in Outlook
      Given the app is loaded with a fake Office that reports an Outlook host and a selected email
      Then the email id box and the "click" button are not shown
      And the id of the selected email is shown under the title

  Rule: Negative and edge cases

    @automate
    Scenario Outline: <id> Bad input in the email id box is handled safely
      Given the app is open in standalone mode
      When I enter <input> in the email id box
      And I press the "click" button
      Then <expected>

      Examples:
        | id | input                                         | expected                                             |
        | N1 | nothing, then spaces only                     | a validation message is shown and nothing is sent    |
        | N2 | a 300-character id containing / + = ?         | the id is accepted without being cut off or changed  |
        | N3 | <script>alert(1)</script>                     | it is shown as plain text and no script runs         |

    @automate
    Scenario: N4 office.js fails to load
      Given the office.js address is blocked
      When I open the app
      Then the app falls back to standalone mode or shows a clear error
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
      # TBC: whether the add-in should show for meeting invites and calendar items

    @manual
    Scenario: N7 Compose and reply mode
      Given I start a new email or a reply in Outlook Web
      Then the add-in button is not shown
      # TBC: confirm compose mode is out of scope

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
