Feature: Retrieve email

  Scenario Outline: Retrieve an existing email by id
    Given the mailbox "ehcp-team-shared-1" is selected
    And the database is setup to contain an email with id "<emailId>" and processing status "<status>"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved with processing status "<status>"

    Examples:
      | emailId        | status      |
      | spec-email-001 | Unprocessed |
      | spec-email-002 | Processed   |

  Scenario: Email cannot be retrieved across mailboxes
    Given the mailbox "ehcp-team-shared-1" is selected
    And the database is setup to contain an email with id "spec-email-005" and processing status "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"spec-email-005" endpoint
    Then the email record should be retrieved with processing status "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-2"/emails/"spec-email-005" endpoint
    Then the response should be not found

  Scenario: Email not present should return not found
    Given the mailbox "ehcp-team-shared-1" is selected
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"spec-email-006" endpoint
    Then the response should be not found

  Scenario: Email with child information extracted but not enough to create a case shows the correct state
    Given the mailbox "ehcp-team-shared-1" is selected
    And the database is setup to contain "scenario-1-single-child-data.json"
    And we setup mock ai extraction to return dataset "scenario-1-single-child-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-1-single-child-graph-email.json"
    When the email record "scenario-1-single-child-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"scenario-1-single-child" endpoint
    Then the email record should be retrieved matching "scenario-1-single-child-expected-result.json"


  Scenario Outline: Email with a fuzzy-matching child folds on a Medium or High score and lists Low possible matches
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key             | value             |
      | emailId         | <emailId>         |
      | conversationId  | <conversationId>  |
      | parentName      | <parentName>      |
      | parentEmail     | <parentEmail>     |
      | expectedMatches | <expectedMatches> |
      | expectedStatus  | <expectedStatus>  |
      | expectedCaseId  | <expectedCaseId>  |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | mosaicId    | <mosaicId>    |
      | dfeId       | <dfeId>       |
      | synergyId   | <synergyId>   |
    And the database is setup to contain "scenario-5-fuzzy-name-possible-matches-data.json"
    And the database contains cases "scenario-5-fuzzy-name-possible-matches-cases.json"
    And we setup mock ai extraction to return dataset "scenario-5-fuzzy-name-possible-matches-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-5-fuzzy-name-possible-matches-graph-email.json"
    When the email record "scenario-5-fuzzy-name-possible-matches-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-5-fuzzy-name-possible-matches-expected-result.json"
# Expected matches are ordered id:ConfidenceBand:score entries separated by semicolons.
# Leave expectedMatches blank to assert an empty possibleCaseMatches array.
# A Medium or High candidate (score 10 or more) folds the email into that case: Folded, expectedCaseId set, expectedMatches blank.
# Low candidates (score below 10) keep the email PendingMatch and list them.
# No candidate and no strong ID keeps the email PendingMatch with no possible matches.
# Strong-ID rows are covered by the strong identifier scenario below.


    Examples:
      | emailId                                | conversationId  | parentName  | parentEmail             | childName     | nhsNumber | dateOfBirth | mosaicId | dfeId | synergyId | expectedMatches                                         | expectedStatus | expectedCaseId        |
      | scenario-5-fuzzy-name-possible-matches | spec-thread-005 | Sam Example | sam.example@example.com | Freddy        |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-fred-bloggs |
      | spec-f-fredd-dob                       | spec-thread-f01 | Sam Example | sam.example@example.com | Fredd         |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-fred-bloggs |
      | spec-f-fred-dob                        | spec-thread-f02 | Sam Example | sam.example@example.com | Fred          |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-fred-bloggs |
      | spec-f-frederick-dob                   | spec-thread-f03 | Sam Example | sam.example@example.com | Frederick     |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-fred-bloggs |
      | spec-f-jones-dob                       | spec-thread-f04 | Sam Example | sam.example@example.com | Jones         |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-jones-smith |
      | spec-f-other-name-dob                  | spec-thread-f05 | Sam Example | sam.example@example.com | Martha        |           | 2020-03-01  |          |       |           | spec-case-fred-bloggs:Low:7;spec-case-jones-smith:Low:7 | PendingMatch   |                       |
      | spec-f-dob-only                        | spec-thread-f06 | Sam Example | sam.example@example.com |               |           | 2020-03-01  |          |       |           | spec-case-fred-bloggs:Low:7;spec-case-jones-smith:Low:7 | PendingMatch   |                       |
      | spec-f-fred-initial-dob                | spec-thread-f07 | Sam Example | sam.example@example.com | F. Bloggs     |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-fred-bloggs |
      | spec-f-jones-initial-dob               | spec-thread-f08 | Sam Example | sam.example@example.com | J. Smith      |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-jones-smith |
      | spec-f-fuzzy-name-only                 | spec-thread-f09 | Sam Example | sam.example@example.com | Freddy        |           |             |          |       |           | spec-case-fred-bloggs:Low:3                             | PendingMatch   |                       |
      | spec-f-fredd-name-only                 | spec-thread-f10 | Sam Example | sam.example@example.com | Fredd         |           |             |          |       |           | spec-case-fred-bloggs:Low:3                             | PendingMatch   |                       |
      | spec-f-jones-name-only                 | spec-thread-f11 | Sam Example | sam.example@example.com | Jones         |           |             |          |       |           | spec-case-jones-smith:Low:3                             | PendingMatch   |                       |
      | spec-f-full-name-only                  | spec-thread-f12 | Sam Example | sam.example@example.com | Fred Bloggs   |           |             |          |       |           | spec-case-fred-bloggs:Low:5                             | PendingMatch   |                       |
      | spec-f-jones-full-only                 | spec-thread-f13 | Sam Example | sam.example@example.com | Jones Smith   |           |             |          |       |           | spec-case-jones-smith:Low:5                             | PendingMatch   |                       |
      | spec-f-exact-fred-dob                  | spec-thread-f14 | Sam Example | sam.example@example.com | Fred Bloggs   |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-fred-bloggs |
      | spec-f-exact-jones-dob                 | spec-thread-f15 | Sam Example | sam.example@example.com | Jones Smith   |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-jones-smith |
      | spec-f-no-evidence                     | spec-thread-f16 | Sam Example | sam.example@example.com |               |           |             |          |       |           |                                                         | PendingMatch   |                       |
      | spec-f-different-dob                   | spec-thread-f17 | Sam Example | sam.example@example.com | Fredster      |           | 2021-03-01  |          |       |           | spec-case-fred-bloggs:Low:3                             | PendingMatch   |                       |
      | spec-f-full-lowercase-only             | spec-thread-f18 | Sam Example | sam.example@example.com | fReD bLoGgS   |           |             |          |       |           | spec-case-fred-bloggs:Low:5                             | PendingMatch   |                       |
      | spec-f-full-lowercase-dob              | spec-thread-f19 | Sam Example | sam.example@example.com | fReD bLoGgS   |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-fred-bloggs |
      | spec-f-different-surname-dob           | spec-thread-f20 | Sam Example | sam.example@example.com | Fred Harper   |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-fred-bloggs |
      | spec-f-fuzzy-first-name-dob            | spec-thread-f21 | Sam Example | sam.example@example.com | Freddy Bloggs |           | 2020-03-01  |          |       |           |                                                         | Folded         | spec-case-fred-bloggs |
      | spec-f-different-name-different-dob    | spec-thread-f22 | Sam Example | sam.example@example.com | Tom           |           | 2019-03-01  |          |       |           |                                                         | PendingMatch   |                       |

  Scenario Outline: Strong identifier matching folds a case or returns scored conflicts
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key             | value             |
      | emailId         | <emailId>         |
      | conversationId  | <conversationId>  |
      | parentName      | <parentName>      |
      | parentEmail     | <parentEmail>     |
      | expectedMatches | <expectedMatches> |
      | expectedStatus  | <expectedStatus>  |
      | expectedCaseId  | <expectedCaseId>  |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | mosaicId    | <mosaicId>    |
      | dfeId       | <dfeId>       |
      | synergyId   | <synergyId>   |
    And the database is setup to contain "scenario-5-fuzzy-name-possible-matches-data.json"
    And the database contains cases "scenario-5-fuzzy-name-possible-matches-cases.json"
    And we setup mock ai extraction to return dataset "scenario-5-fuzzy-name-possible-matches-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-5-fuzzy-name-possible-matches-graph-email.json"
    When the email record "scenario-5-fuzzy-name-possible-matches-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-5-fuzzy-name-possible-matches-expected-result.json"
    And the email child should have matched case id "<expectedCaseId>"
# Expected matches are ordered id:ConfidenceBand:score entries separated by semicolons.
# Leave expectedMatches blank to assert an empty possibleCaseMatches array.
# Strong-ID rows fold when the identifier matches a case, and conflict when identifiers disagree.
# A strong ID that matches no case creates a case (see the strong identifier scenario), not a PendingMatch.

    Examples:
      | emailId                           | conversationId  | parentName  | parentEmail             | childName   | nhsNumber    | dateOfBirth | mosaicId | dfeId   | synergyId | expectedStatus | expectedCaseId        | expectedMatches                                                 |
      | spec-s-nhs-fold                   | spec-thread-s01 | Sam Example | sam.example@example.com | Fred Bloggs | 123 456 7890 | 2020-03-01  |          |         |           | Folded         | spec-case-fred-bloggs |                                                                 |
      | spec-s-dfe-fold                   | spec-thread-s02 | Sam Example | sam.example@example.com | Fred Bloggs |              | 2020-03-01  |          | D-20001 |           | Folded         | spec-case-fred-bloggs |                                                                 |
      | spec-s-mosaic-fold                | spec-thread-s03 | Sam Example | sam.example@example.com | Fred Bloggs |              | 2020-03-01  | M-10001  |         |           | Folded         | spec-case-fred-bloggs |                                                                 |
      | spec-s-synergy-attribute-fold     | spec-thread-s04 | Sam Example | sam.example@example.com | Fred Bloggs |              | 2020-03-01  |          |         | S-1234567 | Folded         | spec-case-fred-bloggs |                                                                 |
      | spec-s-nhs-jones-fold             | spec-thread-s06 | Sam Example | sam.example@example.com | Jones Smith | 456 789 0123 |             |          |         |           | Folded         | spec-case-jones-smith |                                                                 |
      | spec-s-dfe-jones-fold             | spec-thread-s07 | Sam Example | sam.example@example.com | Jones Smith |              |             |          | D-20002 |           | Folded         | spec-case-jones-smith |                                                                 |
      | spec-s-nhs-conflict               | spec-thread-s08 | Sam Example | sam.example@example.com | Alice       | 123 456 7890 | 2021-03-01  |          |         |           | Conflict       |                       | spec-case-fred-bloggs:Medium:10                                 |
      | spec-s-dfe-conflict               | spec-thread-s09 | Sam Example | sam.example@example.com | Alice       |              | 2021-03-01  |          | D-20001 |           | Conflict       |                       | spec-case-fred-bloggs:Medium:10                                 |
      | spec-s-mosaic-conflict            | spec-thread-s10 | Sam Example | sam.example@example.com | Alice       |              | 2021-03-01  | M-10001  |         |           | Conflict       |                       | spec-case-fred-bloggs:Medium:10                                 |
      | spec-s-synergy-attribute-conflict | spec-thread-s11 | Sam Example | sam.example@example.com | Alice       |              | 2021-03-01  |          |         | S-1234567 | Conflict       |                       | spec-case-fred-bloggs:Medium:10                                 |
      | spec-s-competing-ids              | spec-thread-s13 | Sam Example | sam.example@example.com | Alice       | 123 456 7890 |             |          | D-20002 |           | Conflict       |                       | spec-case-fred-bloggs:Medium:10;spec-case-jones-smith:Medium:10 |
      | spec-s-same-case-two-ids          | spec-thread-s14 | Sam Example | sam.example@example.com | Alice       | 123 456 7890 | 2021-03-01  |          | D-20001 |           | Conflict       |                       | spec-case-fred-bloggs:High:20                                   |
      | spec-s-competing-dob-ids          | spec-thread-s15 | Sam Example | sam.example@example.com | Alice       | 123 456 7890 | 2020-03-01  |          | D-20002 |           | Conflict       |                       | spec-case-fred-bloggs:Medium:17;spec-case-jones-smith:Medium:17 |
      | spec-s-exact-name-wrong-dob       | spec-thread-s16 | Sam Example | sam.example@example.com | Fred Bloggs | 123 456 7890 | 2021-03-01  |          |         |           | Conflict       |                       | spec-case-fred-bloggs:Medium:15                                 |
      | spec-s-exact-name-competing-ids   | spec-thread-s17 | Sam Example | sam.example@example.com | Fred Bloggs | 123 456 7890 | 2020-03-01  |          | D-20002 |           | Conflict       |                       | spec-case-fred-bloggs:High:22;spec-case-jones-smith:Medium:17   |

  Scenario Outline: Email with child information extracted and enough information should create a case
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key            | value            |
      | emailId        | <emailId>        |
      | conversationId | <conversationId> |
      | parentName     | <parentName>     |
      | parentEmail    | <parentEmail>    |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | mosaicId    | <mosaicId>    |
      | dfeId       | <dfeId>       |
      | synergyId   | <synergyId>   |
    And the database is setup to contain "case-creation-data.json"
    And we setup mock ai extraction to return dataset "case-creation-ai-extract.json"
    And we setup mock graph api to return dataset "case-creation-graph-email.json"
    When the email record "case-creation-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "case-creation-expected-result.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"<emailId>-caseId" endpoint
    Then the case record should be retrieved matching "case-creation-expected-case-result.json"

    Examples:
      | emailId  | conversationId | parentName  | parentEmail             | childName    | nhsNumber    | dateOfBirth | mosaicId | dfeId   | synergyId |
      | spec-c-1 | spec-thread-c1 | Sam Example | sam.example@example.com | Alex Example | 987 654 3210 |  2016-03-14 |          |         |           |
      | spec-c-1 | spec-thread-c1 | Sam Example | sam.example@example.com | Alex Example | 987 654 3210 |             |          |         |           |
      | spec-c-2 | spec-thread-c2 | Sam Example | sam.example@example.com | Alex Example |              |             |          | D-20001 |           |
      | spec-c-3 | spec-thread-c3 | Sam Example | sam.example@example.com | Alex         |              |             | M-10001  | D-20001 |           |
      | spec-c-3 | spec-thread-c3 | Sam Example | sam.example@example.com | Alex         |              |             | M-10001  |         |           |
      | spec-c-3 | spec-thread-c3 | Sam Example | sam.example@example.com | Alex Example |              |             |          |         | S-1234567 |

  Scenario Outline: Email with a child matching an existing case without conflicts folds and adds new information to the case
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key               | value               |
      | emailId           | <emailId>           |
      | conversationId    | <conversationId>    |
      | parentName        | <parentName>        |
      | parentEmail       | <parentEmail>       |
      | childParentName   | <childParentName>   |
      | childParentEmail  | <childParentEmail>  |
      | childParent2Name  | <childParent2Name>  |
      | childParent2Email | <childParent2Email> |
      | expectedCaseId    | <expectedCaseId>    |
      | expectedStatus    | Folded              |
      | expectedMatches   |                     |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | mosaicId    | <mosaicId>    |
      | dfeId       | <dfeId>       |
      | synergyId   | <synergyId>   |
      | address     | <address>     |
      | gp          | <gp>          |
      | siblings    | <siblings>    |
      | school      | <school>      |
    And the database is setup to contain "scenario-11-identifier-fold-data.json"
    And the database contains cases "scenario-11-identifier-fold-cases.json"
    And we setup mock ai extraction to return dataset "scenario-11-identifier-fold-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-11-identifier-fold-graph-email.json"
    When the email record "scenario-11-identifier-fold-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-11-identifier-fold-expected-result.json"
    And the email child should have matched case id "<expectedCaseId>"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"<expectedCaseId>" endpoint
    Then the case record should be retrieved matching "scenario-11-identifier-fold-<expectedCase>-expected-case.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-leo-grant" endpoint
    Then the case record should be retrieved matching "scenario-11-identifier-fold-leo-unchanged-expected-case.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-omar-sadiq" endpoint
    Then the case record should be retrieved matching "scenario-11-identifier-fold-omar-unchanged-expected-case.json"
# Seeded cases: spec-case-ruby-evans (NHS 666 777 8889, Synergy S-6667778, Mosaic M-60001, GP Dr Shah, Parent Tom Evans, one earlier email, no DOB or DfE),
# spec-case-iris-webb (DOB 2013-12-05, Synergy S-6667781, Mosaic M-60004, Parent Carl Webb, no NHS number),
# spec-case-nora-field (DOB 2014-06-20, NHS 777 888 1112, DfE D-70003, address, GP and sibling, Parent Ann Field),
# spec-case-omar-sadiq (same DOB as Nora Field) and spec-case-leo-grant, which must never change.
# The email is Folded with no possible matches. The case gains the email and any new information, with its source email, and nothing is added twice.
# Changed information is covered by the next scenario.
# expectedCase names the scenario-11-identifier-fold-<expectedCase>-expected-case.json file.

    Examples:
      | emailId                    | conversationId  | parentName  | parentEmail             | childName  | nhsNumber    | dateOfBirth | mosaicId | dfeId   | synergyId | address    | gp      | siblings  | school           | childParentName | childParentEmail      | childParent2Name | childParent2Email       | expectedCaseId       | expectedCase      |
      | spec-u-nhs                 | spec-thread-u01 | Sam Example | sam.example@example.com | Ruby Evans | 666 777 8889 |             |          |         |           |            |         |           |                  |                 |                       |                  |                         | spec-case-ruby-evans | ruby-email-only   |
      | spec-u-synergy             | spec-thread-u02 | Sam Example | sam.example@example.com | Ruby Evans |              |             |          |         | S-6667778 |            |         |           |                  |                 |                       |                  |                         | spec-case-ruby-evans | ruby-email-only   |
      | spec-u-mosaic              | spec-thread-u03 | Sam Example | sam.example@example.com | Ruby Evans |              |             | M-60001  |         |           |            |         |           |                  |                 |                       |                  |                         | spec-case-ruby-evans | ruby-email-only   |
      | spec-u-new-dob             | spec-thread-u04 | Sam Example | sam.example@example.com | Ruby Evans | 666 777 8889 | 2015-07-19  |          |         |           |            |         |           |                  |                 |                       |                  |                         | spec-case-ruby-evans | ruby-dob          |
      | spec-u-new-parent          | spec-thread-u05 | Sam Example | sam.example@example.com | Ruby Evans | 666 777 8889 |             |          |         |           |            |         |           |                  | Tom Evans       | tom.evans@example.com | Megan Evans      | megan.evans@example.com | spec-case-ruby-evans | ruby-parent       |
      | spec-u-new-attributes      | spec-thread-u06 | Sam Example | sam.example@example.com | Ruby Evans | 666 777 8889 |             |          | D-70001 |           |            | Dr Shah |           | Oakfield Primary |                 |                       |                  |                         | spec-case-ruby-evans | ruby-attributes   |
      | spec-u-all-new             | spec-thread-u07 | Sam Example | sam.example@example.com | Ruby Evans | 666 777 8889 | 2015-07-19  |          | D-70001 |           |            | Dr Shah |           | Oakfield Primary | Tom Evans       | tom.evans@example.com | Megan Evans      | megan.evans@example.com | spec-case-ruby-evans | ruby-all          |
      | spec-u-fills-nhs           | spec-thread-u08 | Sam Example | sam.example@example.com | Iris Webb  | 666 777 1110 |             | M-60004  |         |           |            |         |           |                  |                 |                       |                  |                         | spec-case-iris-webb  | iris-nhs          |
      | spec-u-parent-match        | spec-thread-u09 | Sam Example | sam.example@example.com | Ruby Evans |              |             |          |         |           |            |         |           | Oakfield Primary | Tom Evans       | tom.evans@example.com |                  |                         | spec-case-ruby-evans | ruby-parent-match |
      | spec-u-new-id-parent-match | spec-thread-u10 | Sam Example | sam.example@example.com | Ruby Evans |              |             |          | D-70001 |           |            |         |           |                  | Tom Evans       | tom.evans@example.com |                  |                         | spec-case-ruby-evans | ruby-new-dfe      |
      | spec-u-one-high            | spec-thread-u11 | Sam Example | sam.example@example.com | Nora Field |              | 2014-06-20  |          |         |           | 1 Oak Road | Dr Lane | Max Field | Hillside Academy |                 |                       |                  |                         | spec-case-nora-field | nora-school       |
      | spec-u-one-medium          | spec-thread-u12 | Sam Example | sam.example@example.com | Nora Field |              | 2014-06-20  |          |         |           |            |         |           |                  | Joe Field       | joe.field@example.com |                  |                         | spec-case-nora-field | nora-parent       |
      | spec-u-single-medium       | spec-thread-u13 | Sam Example | sam.example@example.com | Iris Webb  |              | 2013-12-05  |          |         |           |            |         |           | Hillside Academy |                 |                       |                  |                         | spec-case-iris-webb  | iris-school       |

  Scenario Outline: Email with a child matching an existing case without conflicts folds and keeps both the old and the changed information
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key               | value               |
      | emailId           | <emailId>           |
      | conversationId    | <conversationId>    |
      | parentName        | <parentName>        |
      | parentEmail       | <parentEmail>       |
      | childParentName   | <childParentName>   |
      | childParentEmail  | <childParentEmail>  |
      | childParentPhone  | <childParentPhone>  |
      | expectedCaseId    | <expectedCaseId>    |
      | expectedStatus    | Folded              |
      | expectedMatches   |                     |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | dfeId       | <dfeId>       |
      | address     | <address>     |
      | gp          | <gp>          |
      | siblings    | <siblings>    |
      | school      | <school>      |
    And the database is setup to contain "scenario-11-identifier-fold-data.json"
    And the database contains cases "scenario-11-changed-information-cases.json"
    And we setup mock ai extraction to return dataset "scenario-11-identifier-fold-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-11-identifier-fold-graph-email.json"
    When the email record "scenario-11-identifier-fold-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-11-identifier-fold-expected-result.json"
    And the email child should have matched case id "<expectedCaseId>"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"<expectedCaseId>" endpoint
    Then the case record should be retrieved matching "scenario-11-changed-information-<expectedCase>-expected-case.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-lena-frost" endpoint
    Then the case record should be retrieved matching "scenario-11-changed-information-lena-unchanged-expected-case.json"
# Seeded cases: spec-case-freya-nolan (NHS 555 666 7771, DOB 2014-09-02, DfE D-80001, school Oakfield Primary, address 1 Elm Road, GP Dr Shah,
# Parent Paula Nolan; everything from an email of 2026-10-01),
# spec-case-hugo-marsh (NHS 555 666 7782, DfE D-80002 and GP Dr Lane from an email of 2026-10-01, school Hillside Academy and
# Parent Rita Marsh from an email of 2026-12-01, no address) and spec-case-lena-frost, which must never change.
# The email processed is dated 2026-11-01, so it is newer than Freya's information and older than some of Hugo's.
# Information is never replaced: a different value is added next to the old one with its own source email, whichever email is newer.
# The date of a value is the date of its source email, which is on the case. A parent with a different email or phone is listed again.
# A parent already on the case is not added again when the email only leaves the email or phone blank.
# Fields on the root of the case, such as the name, stay as they were when the case was created.

    Examples:
      | emailId                  | conversationId  | parentName  | parentEmail             | childName     | nhsNumber    | dateOfBirth | dfeId   | address       | gp      | siblings  | school           | childParentName | childParentEmail      | childParentPhone | expectedCaseId        | expectedCase          |
      | spec-w-dfe               | spec-thread-w01 | Sam Example | sam.example@example.com | Freya Nolan   |              |             | D-80001 |               |         |           |                  |                 |                       |                  | spec-case-freya-nolan | freya-email-only      |
      | spec-w-same-information  | spec-thread-w02 | Sam Example | sam.example@example.com | Freya Nolan   | 555 666 7771 |             |         | 1 Elm Road    | Dr Shah |           | Oakfield Primary | Paula Nolan     | paula.old@example.com | 07700 900101     | spec-case-freya-nolan | freya-email-only      |
      | spec-w-new-school        | spec-thread-w03 | Sam Example | sam.example@example.com | Freya Nolan   | 555 666 7771 |             |         |               |         |           | Hillside Academy |                 |                       |                  | spec-case-freya-nolan | freya-school          |
      | spec-w-new-address-gp    | spec-thread-w04 | Sam Example | sam.example@example.com | Freya Nolan   | 555 666 7771 |             |         | 22 Park Lane  | Dr Lane |           |                  |                 |                       |                  | spec-case-freya-nolan | freya-address-gp      |
      | spec-w-new-parent-email  | spec-thread-w05 | Sam Example | sam.example@example.com | Freya Nolan   | 555 666 7771 |             |         |               |         |           |                  | Paula Nolan     | paula.new@example.com | 07700 900101     | spec-case-freya-nolan | freya-parent-email    |
      | spec-w-new-parent-phone  | spec-thread-w06 | Sam Example | sam.example@example.com | Freya Nolan   | 555 666 7771 |             |         |               |         |           |                  | Paula Nolan     | paula.old@example.com | 07700 900999     | spec-case-freya-nolan | freya-parent-phone    |
      | spec-w-new-name          | spec-thread-w07 | Sam Example | sam.example@example.com | Freya Carter  | 555 666 7771 |             |         |               |         |           |                  |                 |                       |                  | spec-case-freya-nolan | freya-email-only      |
      | spec-w-all-changed       | spec-thread-w08 | Sam Example | sam.example@example.com | Freya Carter  | 555 666 7771 |             |         | 22 Park Lane  | Dr Lane |           | Hillside Academy | Paula Nolan     | paula.new@example.com | 07700 900999     | spec-case-freya-nolan | freya-all             |
      | spec-w-changed-and-new   | spec-thread-w09 | Sam Example | sam.example@example.com | Freya Nolan   | 555 666 7771 |             |         |               |         | Max Nolan | Hillside Academy |                 |                       |                  | spec-case-freya-nolan | freya-changed-and-new |
      | spec-w-left-out          | spec-thread-w10 | Sam Example | sam.example@example.com |               | 555 666 7771 |             |         |               |         |           |                  | Paula Nolan     |                       |                  | spec-case-freya-nolan | freya-email-only      |
      | spec-w-left-out-phone    | spec-thread-w18 | Sam Example | sam.example@example.com |               | 555 666 7771 |             |         |               |         |           |                  | Paula Nolan     | paula.old@example.com |                  | spec-case-freya-nolan | freya-email-only      |
      | spec-w-parent-match      | spec-thread-w11 | Sam Example | sam.example@example.com | Freya Nolan   |              |             |         |               |         |           |                  | Paula Nolan     | paula.new@example.com | 07700 900101     | spec-case-freya-nolan | freya-parent-email    |
      | spec-w-no-identifier     | spec-thread-w12 | Sam Example | sam.example@example.com | Freya Nolan   |              | 2014-09-02  |         |               |         |           | Hillside Academy |                 |                       |                  | spec-case-freya-nolan | freya-school          |
      | spec-w-older-school      | spec-thread-w13 | Sam Example | sam.example@example.com | Hugo Marsh    | 555 666 7782 |             |         |               |         |           | Oakfield Primary |                 |                       |                  | spec-case-hugo-marsh  | hugo-school           |
      | spec-w-older-parent      | spec-thread-w14 | Sam Example | sam.example@example.com | Hugo Marsh    | 555 666 7782 |             |         |               |         |           |                  | Rita Marsh      | rita.old@example.com  | 07700 900111     | spec-case-hugo-marsh  | hugo-parent           |
      | spec-w-older-name        | spec-thread-w15 | Sam Example | sam.example@example.com | Hugo Marshall | 555 666 7782 |             |         |               |         |           |                  |                 |                       |                  | spec-case-hugo-marsh  | hugo-email-only       |
      | spec-w-older-new-address | spec-thread-w16 | Sam Example | sam.example@example.com | Hugo Marsh    | 555 666 7782 |             |         | 9 Mill Street |         |           |                  |                 |                       |                  | spec-case-hugo-marsh  | hugo-new-address      |
      | spec-w-older-and-newer   | spec-thread-w17 | Sam Example | sam.example@example.com | Hugo Marsh    | 555 666 7782 |             |         |               | Dr Shah |           | Oakfield Primary |                 |                       |                  | spec-case-hugo-marsh  | hugo-school-gp        |

  Scenario: Email with no child information is discarded with a rationale
    Given the mailbox "ehcp-team-shared-1" is selected
    And the database is setup to contain "scenario-3-no-child-data.json"
    And we setup mock ai extraction to return dataset "scenario-3-no-child-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-3-no-child-graph-email.json"
    When the email record "scenario-3-no-child-queue.json" is added to the queue
    And we wait for the database processing status to be "Discarded"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"scenario-3-no-child" endpoint
    Then the email record should be retrieved matching "scenario-3-no-child-expected-result.json"

  Scenario: An out-of-office reply is discarded with its rationale
    Given the mailbox "ehcp-team-shared-1" is selected
    And the database is setup to contain "scenario-4-out-of-office-data.json"
    And we setup mock ai extraction to return dataset "scenario-4-out-of-office-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-4-out-of-office-graph-email.json"
    When the email record "scenario-4-out-of-office-queue.json" is added to the queue
    And we wait for the database processing status to be "Discarded"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"scenario-4-out-of-office" endpoint
    Then the email record should be retrieved matching "scenario-4-out-of-office-expected-result.json"


  Scenario Outline: Email with a fuzzy-matching child folds on a parent match and stays pending without one
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key              | value              |
      | emailId          | <emailId>          |
      | conversationId   | <conversationId>   |
      | parentName       | <parentName>       |
      | parentEmail      | <parentEmail>      |
      | childParentName  | <childParentName>  |
      | childParentEmail | <childParentEmail> |
      | expectedMatches  | <expectedMatches>  |
      | expectedStatus   | <expectedStatus>   |
      | expectedCaseId   | <expectedCaseId>   |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | mosaicId    | <mosaicId>    |
      | dfeId       | <dfeId>       |
      | synergyId   | <synergyId>   |
    And the database is setup to contain "scenario-7-low-match-relationships-data.json"
    And the database contains cases "scenario-7-low-match-relationships-cases.json"
    And we setup mock ai extraction to return dataset "scenario-7-low-match-relationships-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-7-low-match-relationships-graph-email.json"
    When the email record "scenario-7-low-match-relationships-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-7-low-match-relationships-expected-result.json"
    And the email child should have matched case id "<expectedCaseId>"
# Seeded cases: spec-case-oliver-hughes (Oliver Hughes, DOB 2018-06-12, NHS 222 333 4445, Parent Grace Hughes, grace.hughes@example.com)
# and spec-case-amelia-khan (Amelia Khan, DOB 2018-06-12, NHS 222 333 5556, Parent Sara Khan, sara.khan@example.com), which must not match.
# parentName / parentEmail are the email sender. childParentName / childParentEmail are the extracted child's Parent relationship.
# A parent match (name or email) folds the email into the case it belongs to. The confidence band comes from the score.
# Sara Khan belongs to Amelia Khan. Amelia does not match on name or DOB, so that parent does not fold the email into Amelia.
# Without a parent match the email stays PendingMatch and lists the Low candidate. Low is a score below 10.
# Expected matches are ordered id:ConfidenceBand:score entries separated by semicolons.


    Examples:
      | emailId                     | conversationId  | parentName  | parentEmail             | childName | nhsNumber | dateOfBirth | mosaicId | dfeId | synergyId | childParentName | childParentEmail         | expectedStatus | expectedCaseId          | expectedMatches               |
      | spec-l-name-parent-email    | spec-thread-l01 | Sam Example | sam.example@example.com | Oli       |           |             |          |       |           | Grace Hughes    | grace.hughes@example.com | Folded         | spec-case-oliver-hughes |                               |
      | spec-l-name-parent-name     | spec-thread-l02 | Sam Example | sam.example@example.com | Oliver    |           |             |          |       |           | Grace Hughes    | other@example.com        | Folded         | spec-case-oliver-hughes |                               |
      | spec-l-name-parent-only     | spec-thread-l03 | Sam Example | sam.example@example.com | Oli       |           |             |          |       |           | Mark Hughes     | grace.hughes@example.com | Folded         | spec-case-oliver-hughes |                               |
      | spec-l-name-initials-parent | spec-thread-l04 | Sam Example | sam.example@example.com | Oliver H  |           |             |          |       |           | Grace Hughes    | other@example.com        | Folded         | spec-case-oliver-hughes |                               |
      | spec-l-name-other-parent    | spec-thread-l05 | Sam Example | sam.example@example.com | Oli       |           |             |          |       |           | Sara Khan       | sara.khan@example.com    | PendingMatch   |                         | spec-case-oliver-hughes:Low:3 |

 
  Scenario Outline: Email with a child whose identifier differs from the matched case is a conflict
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key              | value              |
      | emailId          | <emailId>          |
      | conversationId   | <conversationId>   |
      | parentName       | <parentName>       |
      | parentEmail      | <parentEmail>      |
      | childParentName  | <childParentName>  |
      | childParentEmail | <childParentEmail> |
      | expectedMatches  | <expectedMatches>  |
      | expectedStatus   | <expectedStatus>   |
      | expectedCaseId   | <expectedCaseId>   |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | mosaicId    | <mosaicId>    |
      | dfeId       | <dfeId>       |
      | synergyId   | <synergyId>   |
    And the database is setup to contain "scenario-8-low-match-identifier-mismatch-data.json"
    And the database contains cases "scenario-8-low-match-identifier-mismatch-cases.json"
    And we setup mock ai extraction to return dataset "scenario-8-low-match-identifier-mismatch-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-8-low-match-identifier-mismatch-graph-email.json"
    When the email record "scenario-8-low-match-identifier-mismatch-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-8-low-match-identifier-mismatch-expected-result.json"
    And the email child should have matched case id "<expectedCaseId>"
# Seeded cases: spec-case-isla-patel (Isla Patel, DOB 2017-09-23, NHS 333 444 5556, Synergy S-3334445, DfE D-40001, Mosaic M-30001,
# Parent Raj Patel, raj.patel@example.com) and spec-case-ivy-chen (Ivy Chen, DOB 2017-09-23, NHS 333 444 6667, Parent Lin Chen), which must not match.
# Each row gives the child one identifier that differs from spec-case-isla-patel. The name and parent match that case.
# A strong ID of the same type with a different value is a conflict (rule 5a): Conflict, no matched case, spec-case-isla-patel listed as a candidate.
# The candidate score is the name and parent score: 7, or 5 when the parent email differs.



    Examples:
      | emailId                | conversationId  | parentName  | parentEmail             | childName | nhsNumber    | dateOfBirth | mosaicId | dfeId   | synergyId | childParentName | childParentEmail      | expectedStatus | expectedCaseId | expectedMatches            |
      | spec-l-diff-nhs        | spec-thread-l06 | Sam Example | sam.example@example.com | Isla      | 999 888 7776 |             |          |         |           | Raj Patel       | raj.patel@example.com | Conflict       |                | spec-case-isla-patel:Low:7 |
      | spec-l-diff-mosaic     | spec-thread-l07 | Sam Example | sam.example@example.com | Isla      |              |             | M-39999  |         |           | Raj Patel       | raj.patel@example.com | Conflict       |                | spec-case-isla-patel:Low:7 |
      | spec-l-diff-dfe        | spec-thread-l08 | Sam Example | sam.example@example.com | Isla      |              |             |          | D-49999 |           | Raj Patel       | raj.patel@example.com | Conflict       |                | spec-case-isla-patel:Low:7 |
      | spec-l-diff-synergy    | spec-thread-l09 | Sam Example | sam.example@example.com | Isla      |              |             |          |         | S-3999999 | Raj Patel       | raj.patel@example.com | Conflict       |                | spec-case-isla-patel:Low:7 |
      | spec-l-diff-nhs-parent | spec-thread-l11 | Sam Example | sam.example@example.com | Isla      | 999 888 7776 |             |          |         |           | Raj Patel       | other@example.com     | Conflict       |                | spec-case-isla-patel:Low:5 |


  Scenario Outline: Email with a child matching on date of birth folds on a parent match and stays pending without one
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key              | value              |
      | emailId          | <emailId>          |
      | conversationId   | <conversationId>   |
      | parentName       | <parentName>       |
      | parentEmail      | <parentEmail>      |
      | childParentName  | <childParentName>  |
      | childParentEmail | <childParentEmail> |
      | expectedMatches  | <expectedMatches>  |
      | expectedStatus   | <expectedStatus>   |
      | expectedCaseId   | <expectedCaseId>   |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | mosaicId    | <mosaicId>    |
      | dfeId       | <dfeId>       |
      | synergyId   | <synergyId>   |
    And the database is setup to contain "scenario-9-low-match-dob-data.json"
    And the database contains cases "scenario-9-low-match-dob-cases.json"
    And we setup mock ai extraction to return dataset "scenario-9-low-match-dob-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-9-low-match-dob-graph-email.json"
    When the email record "scenario-9-low-match-dob-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-9-low-match-dob-expected-result.json"
    And the email child should have matched case id "<expectedCaseId>"
# Seeded cases: spec-case-noah-williams (Noah Williams, DOB 2019-05-05, NHS 444 555 6667, Parent Emma Williams, emma.williams@example.com)
# and spec-case-zara-ahmed (Zara Ahmed, DOB 2016-01-20, NHS 444 555 7778, Parent Omar Ahmed), which must not match.
# Leave childParentName / childParentEmail blank for no extracted relationships.
# A date of birth match with a parent match folds the email into spec-case-noah-williams.
# A date of birth match with no parent match stays PendingMatch and lists the Low candidate. Low is a score below 10.
# Expected matches are ordered id:ConfidenceBand:score entries separated by semicolons.


    Examples:
      | emailId                 | conversationId  | parentName  | parentEmail             | childName | nhsNumber | dateOfBirth | mosaicId | dfeId | synergyId | childParentName | childParentEmail          | expectedStatus | expectedCaseId          | expectedMatches               |
      | spec-l-dob-other-name   | spec-thread-l12 | Sam Example | sam.example@example.com | Leo       |           | 2019-05-05  |          |       |           |                 |                           | PendingMatch   |                         | spec-case-noah-williams:Low:7 |
      | spec-l-dob-no-name      | spec-thread-l13 | Sam Example | sam.example@example.com |           |           | 2019-05-05  |          |       |           |                 |                           | PendingMatch   |                         | spec-case-noah-williams:Low:7 |
      | spec-l-dob-parent-email | spec-thread-l14 | Sam Example | sam.example@example.com | Leo       |           | 2019-05-05  |          |       |           | Kate Brown      | emma.williams@example.com | Folded         | spec-case-noah-williams |                               |
      | spec-l-dob-parent-name  | spec-thread-l15 | Sam Example | sam.example@example.com | Leo       |           | 2019-05-05  |          |       |           | Emma Williams   | other@example.com         | Folded         | spec-case-noah-williams |                               |


  Scenario Outline: Email with a child whose identifiers conflict with existing cases lists the matching cases and flags each one
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key              | value              |
      | emailId          | <emailId>          |
      | conversationId   | <conversationId>   |
      | parentName       | <parentName>       |
      | parentEmail      | <parentEmail>      |
      | childParentName  | <childParentName>  |
      | childParentEmail | <childParentEmail> |
      | expectedMatches  | <expectedMatches>  |
      | expectedStatus   | <expectedStatus>   |
      | expectedCaseId   | <expectedCaseId>   |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | mosaicId    | <mosaicId>    |
      | dfeId       | <dfeId>       |
      | synergyId   | <synergyId>   |
    And the database is setup to contain "scenario-10-identifier-conflict-data.json"
    And the database contains cases "scenario-10-identifier-conflict-cases.json"
    And we setup mock ai extraction to return dataset "scenario-10-identifier-conflict-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-10-identifier-conflict-graph-email.json"
    When the email record "scenario-10-identifier-conflict-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-10-identifier-conflict-expected-result.json"
    And the email child should have matched case id "<expectedCaseId>"
    And the case "spec-case-ethan-clarke" should have conflict "<ethanConflict>"
    And the case "spec-case-mia-roberts" should have conflict "<miaConflict>"
    And the case "spec-case-zoe-ward" should have conflict "<zoeConflict>"
    And the case "spec-case-ava-turner" should have conflict "<avaConflict>"
# Seeded cases: spec-case-ethan-clarke (Ethan Clarke, DOB 2016-04-10, NHS 555 666 7778, Synergy S-5556667, DfE D-60001, Mosaic M-50001, Parent Laura Clarke),
# spec-case-mia-roberts (Mia Roberts, DOB 2015-11-02, NHS 555 666 8889, Synergy S-5556668, DfE D-60002, Mosaic M-50002, Parent Dan Roberts),
# spec-case-zoe-ward (Zoe Ward, DOB 2017-01-30, NHS 555 666 9990, Synergy S-5556669, DfE D-60003, Mosaic M-50003, Parent Kim Ward), which must never get a conflict,
# and spec-case-ava-turner (Ava Turner, DOB 2016-08-15, NHS 555 666 1112, no Synergy, DfE or Mosaic, Parent Paul Turner).
# A strong ID matches a case but another ID of the same type, or the date of birth, differs: the child is Conflict, the matching cases are listed,
# and a conflict is added to every matching case, never to the email. The email record has no conflicts field, so the exact email comparison checks that.
# An ID type the case does not hold is not a conflict: the email folds into the case (row spec-i-missing-id-folds).
# Case conflict columns: "Band: matchedOn" for the one conflict this email adds to that case, or blank for no conflicts.
# matchedOn lists the strong IDs that match, then the strong IDs and date of birth that differ. Names are never a conflict.
# Expected matches are ordered id:ConfidenceBand:score entries separated by semicolons. High is a score of 20 or more, Medium 10 to 19.


    Examples:
      | emailId                    | conversationId  | parentName  | parentEmail             | childName    | nhsNumber    | dateOfBirth | mosaicId | dfeId   | synergyId | childParentName | childParentEmail         | expectedStatus | expectedCaseId       | expectedMatches                                                | ethanConflict                                                | miaConflict                                                       | zoeConflict | avaConflict |
      | spec-i-nhs-synergy-differs | spec-thread-i01 | Sam Example | sam.example@example.com | Ethan Clarke | 555 666 7778 | 2016-04-10  |          |         | S-9999999 | Laura Clarke    | laura.clarke@example.com | Conflict       |                      | spec-case-ethan-clarke:High:26                                 | High: NHS number matches; Synergy ID does not match          |                                                                   |             |             |
      | spec-i-nhs-dfe-differs     | spec-thread-i02 | Sam Example | sam.example@example.com | Ethan Clarke | 555 666 7778 | 2016-04-10  |          | D-69999 |           | Laura Clarke    | laura.clarke@example.com | Conflict       |                      | spec-case-ethan-clarke:High:26                                 | High: NHS number matches; DfE ID does not match              |                                                                   |             |             |
      | spec-i-nhs-mosaic-differs  | spec-thread-i03 | Sam Example | sam.example@example.com | Ethan Clarke | 555 666 7778 | 2016-04-10  | M-59999  |         |           | Laura Clarke    | laura.clarke@example.com | Conflict       |                      | spec-case-ethan-clarke:High:26                                 | High: NHS number matches; Mosaic ID does not match           |                                                                   |             |             |
      | spec-i-dfe-nhs-differs     | spec-thread-i04 | Sam Example | sam.example@example.com | Ethan Clarke | 999 999 9999 | 2016-04-10  |          | D-60001 |           | Laura Clarke    | laura.clarke@example.com | Conflict       |                      | spec-case-ethan-clarke:High:26                                 | High: DfE ID matches; NHS number does not match              |                                                                   |             |             |
      | spec-i-synergy-nhs-differs | spec-thread-i05 | Sam Example | sam.example@example.com | Ethan Clarke | 999 999 9999 | 2016-04-10  |          |         | S-5556667 | Laura Clarke    | laura.clarke@example.com | Conflict       |                      | spec-case-ethan-clarke:High:26                                 | High: Synergy ID matches; NHS number does not match          |                                                                   |             |             |
      | spec-i-mosaic-nhs-differs  | spec-thread-i06 | Sam Example | sam.example@example.com | Ethan Clarke | 999 999 9999 | 2016-04-10  | M-50001  |         |           | Laura Clarke    | laura.clarke@example.com | Conflict       |                      | spec-case-ethan-clarke:High:26                                 | High: Mosaic ID matches; NHS number does not match           |                                                                   |             |             |
      | spec-i-nhs-dob-differs     | spec-thread-i07 | Sam Example | sam.example@example.com | Ethan Clarke | 555 666 7778 | 2016-04-11  |          |         |           | Laura Clarke    | laura.clarke@example.com | Conflict       |                      | spec-case-ethan-clarke:Medium:19                               | Medium: NHS number matches; Date of birth does not match     |                                                                   |             |             |
      | spec-i-nhs-two-ids-differ  | spec-thread-i08 | Sam Example | sam.example@example.com | Ethan Clarke | 555 666 7778 | 2016-04-10  |          | D-69999 | S-9999999 | Laura Clarke    | laura.clarke@example.com | Conflict       |                      | spec-case-ethan-clarke:High:26                                 | High: NHS number matches; Synergy ID and DfE ID do not match |                                                                   |             |             |
      | spec-i-ids-two-cases       | spec-thread-i09 | Sam Example | sam.example@example.com | Ethan Clarke | 555 666 7778 | 2016-04-10  |          | D-60002 |           | Laura Clarke    | laura.clarke@example.com | Conflict       |                      | spec-case-ethan-clarke:High:26;spec-case-mia-roberts:Medium:10 | High: NHS number matches; DfE ID does not match              | Medium: DfE ID matches; NHS number and Date of birth do not match |             |             |
      | spec-i-missing-id-folds    | spec-thread-i10 | Sam Example | sam.example@example.com | Ava Turner   | 555 666 1112 | 2016-08-15  |          |         | S-5551112 | Paul Turner     | paul.turner@example.com  | Folded         | spec-case-ava-turner |                                                                |                                                              |                                                                   |             |             |

  Scenario: Email with three children keeps each child's outcome separate
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key     | value                   |
      | emailId | scenario-12-multi-child |
    And the database is setup to contain "scenario-12-multi-child-data.json"
    And the database contains cases "scenario-12-multi-child-cases.json"
    And we setup mock ai extraction to return dataset "scenario-12-multi-child-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-12-multi-child-graph-email.json"
    When the email record "scenario-12-multi-child-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"scenario-12-multi-child" endpoint
    Then the email record should be retrieved matching "scenario-12-multi-child-expected-result.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-ella-frame" endpoint
    Then the case record should be retrieved matching "scenario-12-multi-child-ella-school-expected-case.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-ben-carver" endpoint
    Then the case record should be retrieved matching "scenario-12-multi-child-ben-unchanged-expected-case.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-max-doyle" endpoint
    Then the case record should be retrieved matching "scenario-12-multi-child-max-unchanged-expected-case.json"
    And the case "spec-case-tara-quinn" should have conflict "High: NHS number matches; DfE ID does not match"
# Seeded cases: spec-case-ella-frame (Ella Frame, DOB 2015-02-11, NHS 888 111 2223, DfE D-90001, GP Dr Rowe, Parent Joan Frame),
# spec-case-ben-carver (Ben Carver, DOB 2016-05-22, NHS 888 111 3334, DfE D-90002, GP Dr Pike, Parent Lucy Carver),
# spec-case-tara-quinn (Tara Quinn, DOB 2014-09-03, NHS 888 111 4445, DfE D-90003, Parent Neil Quinn),
# and spec-case-max-doyle (Max Doyle, DOB 2013-07-14, NHS 888 111 5556, DfE D-90004, Parent Rose Doyle), which must never change.
# Child 1, Ella Frame: name and DOB match (Medium 12) and the school is new: Folded, and only Ella's case gets the email and the school.
# Child 2, Ben Moss: only the first name matches Ben Carver (Low 3): PendingMatch. Ben's GP is the GP on Ella's case, so if Ella's
# candidates were used for Ben, Ella's case would be listed too. Only Ben Carver must be listed.
# Child 3, Tara Quinn: NHS, name, DOB and parent match but the DfE ID differs (High 26): Conflict, and only Tara's case gets the conflict.


  
  Scenario Outline: Earlier pending emails matching a newly created case fold into it
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key              | value                     |
      | emailId          | <emailId>                 |
      | conversationId   | <conversationId>          |
      | parentName       | Sam Example               |
      | parentEmail      | sam.example@example.com   |
      | childParentName  | Helen Lindley             |
      | childParentEmail | helen.lindley@example.com |
      | expectedStatus   | Folded                    |
      | expectedMatches  |                           |
    And the child identifiers are
      | identifier  | value            |
      | childName   | Rosa Lindley     |
      | nhsNumber   | 999 222 1113     |
      | dateOfBirth | 2016-06-18       |
      | dfeId       | D-95001          |
      | school      | Oakfield Primary |
      | gp          | Dr Shah          |
    And the database is setup to contain "scenario-13-pending-fold-<earlierEmails>-emails.json"
    And the database is setup to contain "scenario-13-pending-fold-data.json"
    And the database contains cases "scenario-13-pending-fold-cases.json"
    And we setup mock ai extraction to return dataset "scenario-13-pending-fold-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-13-pending-fold-graph-email.json"
    When the email record "scenario-13-pending-fold-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-13-pending-fold-expected-result.json"
    And the earlier emails should be retrieved matching "scenario-13-pending-fold-<earlierEmails>-expected-emails.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"<emailId>-caseId" endpoint
    Then the case record should be retrieved matching "scenario-13-pending-fold-<expectedCase>-expected-case.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-owen-price" endpoint
    Then the case record should be retrieved matching "scenario-13-pending-fold-owen-unchanged-expected-case.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-rosa-hart" endpoint
    Then the case record should be retrieved matching "scenario-13-pending-fold-rosa-hart-unchanged-expected-case.json"
# The same email, dated 2026-11-01, creates the same case in every example: Rosa Lindley, DOB 2016-06-18, NHS 999 222 1113, DfE D-95001,
# school Oakfield Primary, GP Dr Shah, Parent Helen Lindley. The earlier emails are seeded differently per example (earlierEmails column).
# Earlier emails with a PendingMatch child go through the existing rules, compared only with the new case: not with any other case.
# A folded child gets the new case's ID, and its email, relationships and attributes are added to the case. Subject and summary are null.
# Nothing is replaced: a different value is added next to the other one with its own source email, whichever email is newer.
# Seeded cases, which must never change: spec-case-owen-price (Owen Price, DOB 2012-10-10, NHS 999 222 2224, DfE D-95002, Parent Gwen Price) and
# spec-case-rosa-hart (Rosa Hart, DOB 2014-01-09, NHS 999 222 3335, DfE D-95003, address 5 Mill Lane, GP Dr Pike, Parent Dawn Hart).
# Examples with emails that must not fold also have one that must, so they cannot pass because nothing ran. Only none-relevant has none.
# Open item: conflicts between an earlier email and the new case are not covered until their rules are defined.

    Examples:
      | emailId                | conversationId  | earlierEmails   | expectedCase    |
      | spec-p-one-match       | spec-thread-p01 | one-match       | one-email       |
      | spec-p-three-matches   | spec-thread-p02 | three-matches   | three-emails    |
      | spec-p-none-relevant   | spec-thread-p03 | none-relevant   | no-emails       |
      | spec-p-mixed           | spec-thread-p04 | mixed           | one-email       |
      | spec-p-first-name-dob  | spec-thread-p05 | first-name-dob  | one-email       |
      | spec-p-name-parent     | spec-thread-p06 | name-parent     | one-email       |
      | spec-p-nhs-no-name     | spec-thread-p07 | nhs-no-name     | one-email       |
      | spec-p-low-matches     | spec-thread-p08 | low-matches     | one-email       |
      | spec-p-had-low-match   | spec-thread-p09 | had-low-match   | one-email       |
      | spec-p-two-children    | spec-thread-p10 | two-children    | one-email       |
      | spec-p-not-pending     | spec-thread-p11 | not-pending     | one-email       |
      | spec-p-new-information | spec-thread-p12 | new-information | new-information |
      | spec-p-older-changed   | spec-thread-p13 | older-changed   | older-changed   |
      | spec-p-newer-changed   | spec-thread-p14 | newer-changed   | newer-changed   |
      | spec-p-other-case-only | spec-thread-p15 | other-case-only | one-email       |
      | spec-p-both-cases      | spec-thread-p16 | both-cases      | both-cases      |


  Scenario Outline: Email with a child that has one possible case is created or folded by the matching rules
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key              | value              |
      | emailId          | <emailId>          |
      | conversationId   | <conversationId>   |
      | parentName       | <parentName>       |
      | parentEmail      | <parentEmail>      |
      | childParentName  | <childParentName>  |
      | childParentEmail | <childParentEmail> |
      | expectedMatches  | <expectedMatches>  |
      | expectedStatus   | <expectedStatus>   |
      | expectedCaseId   | <expectedCaseId>   |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | mosaicId    | <mosaicId>    |
      | dfeId       | <dfeId>       |
      | synergyId   | <synergyId>   |
      | address     | <address>     |
      | gp          | <gp>          |
      | siblings    | <siblings>    |
      | school      | <school>      |
    And the database is setup to contain "scenario-14-single-candidate-data.json"
    And the database contains cases "scenario-14-single-candidate-cases.json"
    And we setup mock ai extraction to return dataset "scenario-14-single-candidate-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-14-single-candidate-graph-email.json"
    When the email record "scenario-14-single-candidate-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-14-single-candidate-expected-result.json"
    And the email child should have matched case id "<expectedCaseId>"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"<checkCaseId>" endpoint
    Then the case record should be retrieved matching "scenario-14-single-candidate-<expectedCase>-expected-case.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-ruth-ellis" endpoint
    Then the case record should be retrieved matching "scenario-14-single-candidate-ruth-unchanged-expected-case.json"
# Seeded cases: spec-case-harry-stone (Harry Stone, DOB 2015-04-18, NHS 121 212 3434, Mosaic M-71001, no DfE, address 4 Park Lane, GP Dr Moss,
# sibling Lily Stone, Parent Kate Stone, kate.stone@example.com) and spec-case-ruth-ellis (Ruth Ellis, DOB 2012-02-02, NHS 121 212 5656,
# DfE D-71002, Mosaic M-71002, Parent Paul Ellis), which must never change.
# Harry Stone is the only possible case in every example.
# spec-r-new-id-low-name (rule 5c): the DfE ID is a type Harry's case does not hold, and only the first name matches (Low 3), with no parent.
# A new case is created and the email is Folded into it with no possible matches. Harry's case must not change. "created" stands for the new case's ID.
# spec-r-single-high (rule 8b): name, DOB, address, GP and sibling match (High 21), no strong ID and no parent. Folded into Harry's case,
# which gains the email and the new school.
# expectedCase names the scenario-14-single-candidate-<expectedCase>-expected-case.json file for the case in checkCaseId.
# Expected matches are ordered id:ConfidenceBand:score entries separated by semicolons. Low is below 10, Medium 10 to 19, High 20 and above.

    Examples:
      | emailId                | conversationId  | parentName  | parentEmail             | childName   | nhsNumber | dateOfBirth | mosaicId | dfeId   | synergyId | address     | gp      | siblings   | school       | childParentName | childParentEmail       | expectedStatus | expectedCaseId        | expectedMatches             | checkCaseId           | expectedCase    |
      | spec-r-new-id-low-name | spec-thread-r01 | Sam Example | sam.example@example.com | Harry       |           |             |          | D-71009 |           |             |         |            |              |                 |                        | Folded         | created               |                             | created               | new-case        |
      | spec-r-single-high     | spec-thread-r02 | Sam Example | sam.example@example.com | Harry Stone |           | 2015-04-18  |          |         |           | 4 Park Lane | Dr Moss | Lily Stone | Park Primary |                 |                        | Folded         | spec-case-harry-stone |                             | spec-case-harry-stone | harry-school    |

  Scenario Outline: Email with a child is folded or given a new case under the agreed matching rules
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key              | value              |
      | emailId          | <emailId>          |
      | conversationId   | <conversationId>   |
      | parentName       | <parentName>       |
      | parentEmail      | <parentEmail>      |
      | childParentName  | <childParentName>  |
      | childParentEmail | <childParentEmail> |
      | expectedMatches  | <expectedMatches>  |
      | expectedStatus   | <expectedStatus>   |
      | expectedCaseId   | <expectedCaseId>   |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | dfeId       | <dfeId>       |
    And the database is setup to contain "scenario-15-agreed-rules-data.json"
    And the database contains cases "scenario-15-agreed-rules-cases.json"
    And we setup mock ai extraction to return dataset "scenario-15-agreed-rules-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-15-agreed-rules-graph-email.json"
    When the email record "scenario-15-agreed-rules-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-15-agreed-rules-expected-result.json"
    And the email child should have matched case id "<expectedCaseId>"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"<checkCaseId>" endpoint
    Then the case record should be retrieved matching "scenario-15-agreed-rules-<expectedCase>-expected-case.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-zoe-quill" endpoint
    Then the case record should be retrieved matching "scenario-15-agreed-rules-zoe-unchanged-expected-case.json"
# Seeded cases are in scenario-15-agreed-rules-cases.json, one small family per example, plus spec-case-zoe-quill, which must never change.
# spec-t-new-id-name-dob (rule 5b, Coverage Review A1): Amber Lane's case has the same name and DOB but no DfE ID. The email is Folded
# into it and the new DfE ID is added. It does not create a case through 5c.
# spec-t-diff-nhs-name-only (rule 5c, A8): Bella Ford's case has a different NHS number, and only the name matches (Low 5, no parent).
# A second case is created and Bella's case must not change. "created" stands for the new case's ID.
# expectedCase names the scenario-15-agreed-rules-<expectedCase>-expected-case.json file for the case in checkCaseId.

    Examples:
      | emailId                   | conversationId  | parentName  | parentEmail             | childName  | nhsNumber    | dateOfBirth | dfeId   | childParentName | childParentEmail | expectedStatus | expectedCaseId       | expectedMatches | checkCaseId          | expectedCase    |
      | spec-t-new-id-name-dob    | spec-thread-t01 | Sam Example | sam.example@example.com | Amber Lane |              | 2014-03-01  | D-81001 |                 |                  | Folded         | spec-case-amber-lane |                 | spec-case-amber-lane | amber-new-id    |
      | spec-t-diff-nhs-name-only | spec-thread-t02 | Sam Example | sam.example@example.com | Bella Ford | 131 313 9002 |             |         |                 |                  | Folded         | created              |                 | spec-case-bella-ford | bella-unchanged |

  Scenario Outline: Email with a child is given Conflict or PendingMatch under the agreed matching rules
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key              | value              |
      | emailId          | <emailId>          |
      | conversationId   | <conversationId>   |
      | parentName       | <parentName>       |
      | parentEmail      | <parentEmail>      |
      | childParentName  | <childParentName>  |
      | childParentEmail | <childParentEmail> |
      | expectedMatches  | <expectedMatches>  |
      | expectedStatus   | <expectedStatus>   |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | address     | <address>     |
      | gp          | <gp>          |
      | siblings    | <siblings>    |
      | parentNeeds | <parentNeeds> |
    And the database is setup to contain "scenario-15-agreed-rules-data.json"
    And the database contains cases "scenario-15-agreed-rules-cases.json"
    And we setup mock ai extraction to return dataset "scenario-15-agreed-rules-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-15-agreed-rules-graph-email.json"
    When the email record "scenario-15-agreed-rules-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-15-agreed-rules-expected-result.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-zoe-quill" endpoint
    Then the case record should be retrieved matching "scenario-15-agreed-rules-zoe-unchanged-expected-case.json"
# Seeded cases are in scenario-15-agreed-rules-cases.json, one small family per example, plus spec-case-zoe-quill, which must never change.
# spec-t-nhs-and-name-dob (rule 5a, A9): the NHS number matches Gary Holt's first case (High 22), and name and DOB match his second (Medium 12).
# spec-t-parent-needs (rule 8a, B12): name and parentNeeds match Jack Lowe. The score is Low 7: 5 for the name and 2 for parentNeeds.
# The other agreed-rules examples are in the @todo outline below, until tickets 5189 and 5191 are delivered.
# Expected matches are ordered id:ConfidenceBand:score entries separated by semicolons. Low is below 10, Medium 10 to 19, High 20 and above.

    Examples:
      | emailId                    | conversationId  | parentName  | parentEmail             | childName   | nhsNumber    | dateOfBirth | address     | gp     | siblings | parentNeeds          | childParentName | childParentEmail       | expectedStatus | expectedMatches                                             |
      | spec-t-nhs-and-name-dob    | spec-thread-t07 | Sam Example | sam.example@example.com | Gary Holt   | 131 313 0008 | 2014-03-08  |             |        |          |                      |                 |                        | Conflict       | spec-case-gary-holt:High:22;spec-case-gary-holt-2:Medium:12 |
      | spec-t-parent-needs        | spec-thread-t10 | Sam Example | sam.example@example.com | Jack Lowe   |              |             |             |        |          | Needs an interpreter |                 |                        | PendingMatch   | spec-case-jack-lowe:Low:7                                   |

# Skipped by the test run (Category!=todo) until tickets 5189 and 5191 are delivered.
# The rows below still expect today's behaviour. When a ticket is delivered, update its rows to the agreed rules,
# move them back into the outline above and remove this copy once it is empty.
  @todo
  Scenario Outline: Email with a child is given Conflict or PendingMatch under the agreed matching rules (pending tickets 5189 and 5191)
    Given the mailbox "ehcp-team-shared-1" is selected
    And the scenario values are
      | key              | value              |
      | emailId          | <emailId>          |
      | conversationId   | <conversationId>   |
      | parentName       | <parentName>       |
      | parentEmail      | <parentEmail>      |
      | childParentName  | <childParentName>  |
      | childParentEmail | <childParentEmail> |
      | expectedMatches  | <expectedMatches>  |
      | expectedStatus   | <expectedStatus>   |
    And the child identifiers are
      | identifier  | value         |
      | childName   | <childName>   |
      | nhsNumber   | <nhsNumber>   |
      | dateOfBirth | <dateOfBirth> |
      | address     | <address>     |
      | gp          | <gp>          |
      | siblings    | <siblings>    |
      | parentNeeds | <parentNeeds> |
    And the database is setup to contain "scenario-15-agreed-rules-data.json"
    And the database contains cases "scenario-15-agreed-rules-cases.json"
    And we setup mock ai extraction to return dataset "scenario-15-agreed-rules-ai-extract.json"
    And we setup mock graph api to return dataset "scenario-15-agreed-rules-graph-email.json"
    When the email record "scenario-15-agreed-rules-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"<emailId>" endpoint
    Then the email record should be retrieved matching "scenario-15-agreed-rules-expected-result.json"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/cases/"spec-case-zoe-quill" endpoint
    Then the case record should be retrieved matching "scenario-15-agreed-rules-zoe-unchanged-expected-case.json"
# Ticket 5189: every Conflict should record a conflict on each candidate case, with matchedOn. Today only the email lists the candidates.
# spec-t-parent-and-medium (rule 6b, A2): the parent and first name match Callie Cole (Low 7), and Calvin Cole is Medium 10 on first name and DOB.
# spec-t-two-parent-matches (rule 6b, A3): "Dom" and the parent match both Dominic and Dominique Dale (Low 7 each).
# spec-t-parent-dob-differs (rule 6a, clash, A4): name and parent match Ethan Moore (Low 9), but the DOB is a day out.
# spec-t-high-and-medium (rule 7e, A7): Finn Hart's first case matches on name, DOB, address, GP and sibling (High 21),
# and his second case on name and DOB (Medium 12).
# spec-t-address-dob-differs (rule 8b, clash, A10): name and address match Hugo Reed (Medium 10), but the DOB differs.
# Ticket 5191: a no-name strong-ID email should list its DOB candidates.
# spec-t-unknown-id-no-name (rule 5c, B7): the NHS number matches no case and there is no name. Only the DOB matches Isla Kerr (Low 7).
# Today no case is listed. After 5191 it should list spec-case-isla-kerr:Low:7, with a guard row for the same email without the NHS number.

    Examples:
      | emailId                    | conversationId  | parentName  | parentEmail             | childName   | nhsNumber    | dateOfBirth | address     | gp     | siblings | parentNeeds          | childParentName | childParentEmail       | expectedStatus | expectedMatches                                             |
      | spec-t-parent-and-medium   | spec-thread-t03 | Sam Example | sam.example@example.com | Cal         |              | 2014-03-03  |             |        |          |                      | Dana Cole       | dana.cole@example.com  | Conflict       | spec-case-calvin-cole:Medium:10;spec-case-callie-cole:Low:7 |
      | spec-t-two-parent-matches  | spec-thread-t04 | Sam Example | sam.example@example.com | Dom         |              |             |             |        |          |                      | Erin Dale       | erin.dale@example.com  | Conflict       | spec-case-dominic-dale:Low:7;spec-case-dominique-dale:Low:7 |
      | spec-t-parent-dob-differs  | spec-thread-t05 | Sam Example | sam.example@example.com | Ethan Moore |              | 2014-03-06  |             |        |          |                      | Faye Moore      | faye.moore@example.com | Conflict       | spec-case-ethan-moore:Low:9                                 |
      | spec-t-high-and-medium     | spec-thread-t06 | Sam Example | sam.example@example.com | Finn Hart   |              | 2014-03-07  | 7 Elm Road  | Dr Lee | Ava Hart |                      |                 |                        | Conflict       | spec-case-finn-hart:High:21;spec-case-finn-hart-2:Medium:12 |
      | spec-t-address-dob-differs | spec-thread-t08 | Sam Example | sam.example@example.com | Hugo Reed   |              | 2010-01-10  | 10 Oak Road |        |          |                      |                 |                        | Conflict       | spec-case-hugo-reed:Medium:10                               |
      | spec-t-unknown-id-no-name  | spec-thread-t09 | Sam Example | sam.example@example.com |             | 131 313 9011 | 2014-03-11  |             |        |          |                      |                 |                        | PendingMatch   |                                                             |
