@ai_eval
Feature: Foundry extraction accuracy

  Scenario: Foundry extraction meets the accuracy target across labelled samples
    Given the labelled extraction samples
    And the Foundry extraction agent is used for extraction
    When the Foundry extraction agent extracts each sample 3 times
    Then the extraction accuracy is at least 99%
    And no extracted field is wrong
