# US-0012 (5112): Show possible cases for an unresolved email and open a candidate case.
# Subtasks: 5114 candidate list and selection navigation, 5115 empty/single/multiple candidates,
#           5176 not relevant and other email status tests. Automation: 5184.
#
# How these run (once the step code exists):
#   @automate  standalone page (index.html) with the GetEmail API answered by Playwright (fake responses)
#   @e2e       standalone page against the real API (rake up) and seeded Cosmos data
#
# API facts this file relies on (src/Ehcp.Core/Documents.cs and DocumentRules.cs):
#   - Only children with status PendingMatch or Conflict can have possibleCaseMatches.
#   - A Folded child has a matchedCaseId and no possible cases.
#   - A possible case has entityId, confidenceBand (VeryLow, Low, Medium, High, VeryHigh, Confirmed) and an optional score.
#   - Email status is Unprocessed, Processing, Processed, Failed or Discarded; Discarded always has a rationale.
#
# Status: @wip on the Feature, so the normal run and the pipeline skip every scenario.
# A scenario whose steps have no code yet FAILS if run on purpose (never a false pass).
# "TBC" marks an expected result that depends on an open question to the devs or the BA.

@US-0012 @wip
Feature: Possible cases for an unresolved email
  As a User viewing an email which is not linked to a confirmed case,
  I want to see the possible cases returned by the assistant,
  so that I can inspect a candidate's details.

  Background:
    Given the app is open in standalone mode

  Rule: Possible cases are shown for an unresolved child (AC1, AC6, 5115)

    @automate
    Scenario: P1 One possible case is shown for a PendingMatch child
      Given the API returns email "spec-p1" with child "Amy Pond" in status "PendingMatch" and possible cases:
        | entityId    | confidenceBand | score |
        | case-p1-001 | Medium         | 14    |
      When I look up email "spec-p1"
      Then under child "Amy Pond" these possible cases are shown in this order:
        | entityId    | confidenceBand | score |
        | case-p1-001 | Medium         | 14    |

    @automate
    Scenario: P2 Several possible cases are all shown
      Given the API returns email "spec-p2" with child "Rory Williams" in status "PendingMatch" and possible cases:
        | entityId    | confidenceBand | score |
        | case-p2-001 | High           | 22    |
        | case-p2-002 | Medium         | 15    |
        | case-p2-003 | Low            | 8     |
      When I look up email "spec-p2"
      Then under child "Rory Williams" these possible cases are shown in this order:
        | entityId    | confidenceBand | score |
        | case-p2-001 | High           | 22    |
        | case-p2-002 | Medium         | 15    |
        | case-p2-003 | Low            | 8     |

    @automate
    Scenario: P3 A Conflict child also shows its possible cases
      Given the API returns email "spec-p3" with child "Clara Oswald" in status "Conflict" and possible cases:
        | entityId    | confidenceBand | score |
        | case-p3-001 | High           | 21    |
        | case-p3-002 | High           | 20    |
      When I look up email "spec-p3"
      Then the status "Conflict" is shown for child "Clara Oswald"
      And under child "Clara Oswald" these possible cases are shown in this order:
        | entityId    | confidenceBand | score |
        | case-p3-001 | High           | 21    |
        | case-p3-002 | High           | 20    |
      # TBC: confirm Conflict children should list candidates the same way as PendingMatch

    @automate
    Scenario: P4 A Folded child shows its matched case and no possible-case list
      Given the API returns email "spec-p4" with child "Donna Noble" in status "Folded" matched to case "case-p4-001"
      When I look up email "spec-p4"
      Then the matched case "case-p4-001" is shown for child "Donna Noble"
      And no possible-case list is shown for child "Donna Noble"

    @automate
    Scenario: P5 No possible cases shows a clear empty state (AC4)
      Given the API returns email "spec-p5" with child "Martha Jones" in status "PendingMatch" and no possible cases
      When I look up email "spec-p5"
      Then the message "No possible matches available" is shown for child "Martha Jones"
      # TBC: the app says "No possible matches."; the AC says "no possible matches available"

    @automate
    Scenario: P6 An Unprocessed child shows its status and no possible-case list
      Given the API returns email "spec-p6" with child "Rose Tyler" in status "Unprocessed" and no possible cases
      When I look up email "spec-p6"
      Then the status "Unprocessed" is shown for child "Rose Tyler"
      And no possible-case list is shown for child "Rose Tyler"
      # TBC: what the user should see for a child that is not matched yet

  Rule: Each possible case can be told apart (AC2)

    @automate
    Scenario: P7 Each possible case shows enough to tell it apart
      Given the API returns email "spec-p7" with child "Amy Pond" in status "PendingMatch" and possible cases:
        | entityId    | confidenceBand | score |
        | case-p7-001 | High           | 22    |
        | case-p7-002 | Medium         | 12    |
      When I look up email "spec-p7"
      Then each possible case under child "Amy Pond" shows its case id and confidence band
      And each possible case shows the case's child name and identifiers where the API provides them
      # TBC: the API gives only entityId, confidenceBand and score; AC2 and 5114 ask for the child name. Where does the name come from?

    @automate
    Scenario: P8 Two possible cases for children with the same name are told apart
      Given the API returns email "spec-p8" with child "Jack Harkness" in status "Conflict" and possible cases:
        | entityId    | confidenceBand | score |
        | case-p8-001 | Medium         | 13    |
        | case-p8-002 | Medium         | 13    |
      And both possible cases are for a child named "Jack Harkness"
      When I look up email "spec-p8"
      Then the two possible cases under child "Jack Harkness" look different from each other
      # They differ by case id today; TBC whether a date of birth or identifier is shown as well

    @automate
    Scenario: P9 A possible case without a score shows no score
      Given the API returns email "spec-p9" with child "River Song" in status "PendingMatch" and possible cases:
        | entityId    | confidenceBand | score |
        | case-p9-001 | Low            |       |
      When I look up email "spec-p9"
      Then possible case "case-p9-001" is shown with confidence band "Low"
      And no score is shown for possible case "case-p9-001"

  Rule: API order and score are kept as given (AC5, 5115)

    @automate
    Scenario: P10 The list keeps the API order, even when it is not sorted by score
      Given the API returns email "spec-p10" with child "Wilfred Mott" in status "PendingMatch" and possible cases:
        | entityId     | confidenceBand | score |
        | case-p10-001 | Low            | 6     |
        | case-p10-002 | High           | 23    |
        | case-p10-003 | Medium         | 11    |
      When I look up email "spec-p10"
      Then under child "Wilfred Mott" these possible cases are shown in this order:
        | entityId     | confidenceBand | score |
        | case-p10-001 | Low            | 6     |
        | case-p10-002 | High           | 23    |
        | case-p10-003 | Medium         | 11    |

    @automate
    Scenario: P11 Scores are shown exactly as the API gives them and never recalculated
      Given the API returns email "spec-p11" with child "Sarah Jane Smith" in status "PendingMatch" and possible cases:
        | entityId     | confidenceBand | score |
        | case-p11-001 | High           | 20    |
        | case-p11-002 | Medium         | 12.5  |
      When I look up email "spec-p11"
      Then possible case "case-p11-001" shows score "20"
      And possible case "case-p11-002" shows score "12.5"
      And no other score or ranking is shown
      # TBC: AC5 says no new score is shown; 5114 says show the score. Confirm showing the API score is wanted

  Rule: Selecting a possible case opens its case details without changing anything (AC3, 5114)

    @automate
    Scenario: P12 Selecting a possible case opens that case's details
      Given the API returns email "spec-p12" with child "Amy Pond" in status "PendingMatch" and possible cases:
        | entityId     | confidenceBand | score |
        | case-p12-001 | High           | 22    |
        | case-p12-002 | Medium         | 14    |
      And the API returns case details for "case-p12-002"
      When I look up email "spec-p12"
      And I select possible case "case-p12-002"
      Then the case details view for "case-p12-002" is shown

    @automate
    Scenario: P13 Back returns to the same list in the same order
      Given the API returns email "spec-p13" with child "Amy Pond" in status "PendingMatch" and possible cases:
        | entityId     | confidenceBand | score |
        | case-p13-001 | High           | 22    |
        | case-p13-002 | Medium         | 14    |
      And the API returns case details for "case-p13-001"
      When I look up email "spec-p13"
      And I select possible case "case-p13-001"
      And I press the "Back" button
      Then under child "Amy Pond" these possible cases are shown in this order:
        | entityId     | confidenceBand | score |
        | case-p13-001 | High           | 22    |
        | case-p13-002 | Medium         | 14    |

    @automate
    Scenario: P14 Selecting a possible case sends no change to the API
      Given the API returns email "spec-p14" with child "Amy Pond" in status "PendingMatch" and possible cases:
        | entityId     | confidenceBand | score |
        | case-p14-001 | High           | 22    |
      And the API returns case details for "case-p14-001"
      And every request the app sends is being recorded
      When I look up email "spec-p14"
      And I select possible case "case-p14-001"
      And I press the "Back" button
      Then the app sent only GET requests

    @automate
    Scenario: P15 A possible case whose details cannot be found shows a clear message
      Given the API returns email "spec-p15" with child "Amy Pond" in status "PendingMatch" and possible cases:
        | entityId     | confidenceBand | score |
        | case-p15-001 | High           | 22    |
      And the API answers the case details for "case-p15-001" with 404 not found
      When I look up email "spec-p15"
      And I select possible case "case-p15-001"
      Then a clear "case not found" message is shown
      And I can go back to the list
      # TBC: exact wording; case lookup failures are built in US-0013 (5111)

  Rule: Multi-child emails are grouped per child (AC7)

    @automate
    Scenario: P16 Each child's possible cases are grouped under that child
      Given the API returns email "spec-p16" with these children:
        | child     | status       | possible cases                               |
        | Amy Pond  | PendingMatch | case-p16-001 High 22, case-p16-002 Medium 14 |
        | Rory Pond | PendingMatch | case-p16-003 Medium 12                       |
      When I look up email "spec-p16"
      Then the children are shown in this order: "Amy Pond", "Rory Pond"
      And only "case-p16-001" and "case-p16-002" are shown under child "Amy Pond"
      And only "case-p16-003" is shown under child "Rory Pond"

    @automate
    Scenario: P17 A mix of folded, unresolved and empty children is shown correctly
      Given the API returns email "spec-p17" with these children:
        | child       | status       | possible cases         | matched case |
        | Amy Pond    | Folded       |                        | case-p17-001 |
        | Rory Pond   | PendingMatch | case-p17-002 Medium 14 |              |
        | Melody Pond | PendingMatch |                        |              |
      When I look up email "spec-p17"
      Then the matched case "case-p17-001" is shown for child "Amy Pond"
      And only "case-p17-002" is shown under child "Rory Pond"
      And the empty possible-cases message is shown for child "Melody Pond"

    @automate
    Scenario: P18 The same possible case under two children is shown under both
      Given the API returns email "spec-p18" with these children:
        | child     | status       | possible cases         |
        | Amy Pond  | PendingMatch | case-p18-001 Medium 14 |
        | Rory Pond | PendingMatch | case-p18-001 Medium 12 |
      When I look up email "spec-p18"
      Then "case-p18-001" is shown under child "Amy Pond" with score "14"
      And "case-p18-001" is shown under child "Rory Pond" with score "12"

  Rule: Email status is shown clearly (5176)

    @automate
    Scenario: P19 A Discarded (not relevant) email shows its status and reason and no possible cases
      Given the API returns email "spec-p19" with status "Discarded", rationale "Not about an EHCP case" and no children
      When I look up email "spec-p19"
      Then the email status "Discarded" is shown
      And the reason "Not about an EHCP case" is shown
      And no possible-case list is shown
      # TBC: 5176 says "not relevant"; the API status is Discarded. Confirm the wording the user should see

    @automate
    Scenario Outline: <id> Email status <status> is shown clearly with no possible cases
      Given the API returns email "<email>" with status "<status>" and no children
      When I look up email "<email>"
      Then the email status "<status>" is shown
      And no possible-case list is shown

      Examples:
        | id   | email     | status      |
        | P20a | spec-p20a | Unprocessed |
        | P20b | spec-p20b | Processing  |
        | P20c | spec-p20c | Failed      |
      # TBC: 5176 says "other statuses to be agreed"; these are the statuses the API has today

    @automate
    Scenario: P21 A processed email with no children says so
      Given the API returns email "spec-p21" with status "Processed" and no children
      When I look up email "spec-p21"
      Then the message "No extracted children." is shown

  Rule: Negative and edge cases

    @automate
    Scenario: P22 A child without a name still shows its possible cases
      Given the API returns email "spec-p22" with a child with no name in status "PendingMatch" and possible cases:
        | entityId     | confidenceBand | score |
        | case-p22-001 | Medium         | 12    |
      When I look up email "spec-p22"
      Then a child called "Unnamed child" is shown
      And possible case "case-p22-001" is shown under it

    @automate
    Scenario: P23 A long list of possible cases is all shown and usable
      Given the API returns email "spec-p23" with child "Amy Pond" in status "PendingMatch" and 20 possible cases
      When I look up email "spec-p23"
      Then all 20 possible cases are shown under child "Amy Pond" in the API order
      And the page can be scrolled to the last one with nothing overlapping

    @automate
    Scenario: P24 The same case id twice under one child does not break the list
      Given the API returns email "spec-p24" with child "Amy Pond" in status "PendingMatch" and possible cases:
        | entityId     | confidenceBand | score |
        | case-p24-001 | High           | 22    |
        | case-p24-001 | Medium         | 14    |
      When I look up email "spec-p24"
      Then both rows are shown under child "Amy Pond"
      And there are no errors in the browser console
      # The app uses the case id as the list key, so a duplicate could hide a row; TBC whether the API can ever send this

    @automate
    Scenario: P25 Script text in a child name or case id is shown as plain text
      Given the API returns email "spec-p25" with child "<img src=x onerror=alert(1)>" in status "PendingMatch" and possible cases:
        | entityId                  | confidenceBand | score |
        | <script>alert(1)</script> | Low            | 5     |
      When I look up email "spec-p25"
      Then the child name and case id are shown as plain text
      And no script runs

    @automate
    Scenario: P26 Looking up another email replaces the previous possible cases
      Given the API returns email "spec-p26a" with child "Amy Pond" in status "PendingMatch" and possible cases:
        | entityId      | confidenceBand | score |
        | case-p26a-001 | High           | 22    |
      And the API returns email "spec-p26b" with child "Rory Pond" in status "PendingMatch" and possible cases:
        | entityId      | confidenceBand | score |
        | case-p26b-001 | Medium         | 13    |
      When I look up email "spec-p26a"
      And I look up email "spec-p26b"
      Then possible case "case-p26b-001" is shown
      And possible case "case-p26a-001" is not shown

  Rule: End to end against the real API (rake up)

    @e2e
    Scenario: P27 A seeded email with possible cases shows them in the API order
      Given the services are running with seeded data
      And a seeded email has a child in status "PendingMatch" with possible cases
      When I look up that email
      Then the possible cases are shown in the same order as the GetEmail API returns them
      # Seed with our own spec-t-* style data, as the Specs do; never rely on data another scenario may delete

    @e2e
    Scenario: P28 Selecting a possible case changes nothing in the database
      Given the services are running with seeded data
      And a seeded email has a child in status "PendingMatch" with possible cases
      When I look up that email
      And I select its first possible case
      And I press the "Back" button
      Then the email and the case documents in Cosmos are unchanged
