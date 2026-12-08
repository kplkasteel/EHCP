Feature: Real AI extraction

  @integration
  Scenario: Real AI extraction populates a child without the mock extraction service
    Given the mailbox "ehcp-team-shared-1" is selected
    And the database is setup to contain "scenario-1-single-child-data.json"
    And the Foundry extraction agent is used for extraction
    And we setup mock graph api to return dataset "scenario-1-single-child-graph-email.json"
    When the email record "scenario-1-single-child-queue.json" is added to the queue
    And we wait for the database processing status to be "Processed"
    When a request is made to the /mailbox/"ehcp-team-shared-1"/emails/"scenario-1-single-child" endpoint
    Then the email record should be retrieved matching "scenario-1-single-child-foundry-expected-result.json"

