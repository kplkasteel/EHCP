@US-0012 @automate
Feature: US-0012 candidate lookup smoke tests
  Background:
    Given the app is open in standalone mode

  Scenario Outline: Show zero, one or several candidates in API order
    Given the US-0012 email API returns <count> candidates
    When I perform the US-0012 standalone lookup
    Then the US-0012 candidate list displays <count> cases in API order
    Examples:
      | count |
      | 0     |
      | 1     |
      | 3     |

  Scenario: Candidate selection retrieves details and Back preserves order
    Given the US-0012 email API returns 3 candidates
    And the US-0012 case details endpoint is available
    When I perform the US-0012 standalone lookup
    And I open the second US-0012 candidate
    Then the US-0012 case details are visible
    When I return from the US-0012 case details
    Then the US-0012 candidate list displays 3 cases in API order

  Scenario: Multiple children have separate candidate lists
    Given the US-0012 email API returns two children
    When I perform the US-0012 standalone lookup
    Then the US-0012 candidates are grouped by child
