# Email matching rules

Rules for matching an extracted child to existing cases. Each step in the flow below is labelled with its rule ID. Example IDs refer to `tests/Ehcp.Specs/Features/GetEmail.feature`.

Statuses: **Folded** (linked to a case), **Conflict** (candidates listed, conflict recorded), **PendingMatch** (no link, candidates listed where there are any).

Score bands: **Low** below 10, **Medium** 10 to 19, **High** 20 and above.

Score weights: each shared strong ID 10, DOB 7, address 5, exact name 5, first name or initials 3 (only the best name match counts), parent name 2, parent email 2, GP 2, siblings 2, parentNeeds 2.

**Clash:** the case's DOB differs from the email's, or the case holds a strong ID of the same type with a different value. A value missing on either side is never a clash.

## Rules

1. **Children extracted? No:** discard the email and log the reason.
2. **Find candidates:** cases matching on name, DOB, parent or a strong ID.
   Strong IDs are NHS number, Mosaic, DfE and Synergy. DOB is a scored attribute, not a strong ID.
3. **No candidates:**
   - 3a. Strong ID and name present: create a case, Folded, no possible matches.
   - 3b. Otherwise: PendingMatch, no possible matches.
4. **Candidates found:** if the email has a strong ID, go to step 5. Otherwise go to step 6.
5. **Strong ID on the email:** step 5 looks at the candidates that share a strong ID with the email, or have exactly the same name and DOB.
   - 5a. More than one such candidate, or one that clashes: Conflict, list candidates, add conflict.
   - 5b. Exactly one such candidate and no clash: Folded, update the case. A strong ID the case does not hold yet is added to it.
   - 5c. No such candidate: check the other candidates with steps 6 to 8. If they give Folded or Conflict, use that. Otherwise, if the name is present, create a case, Folded, no possible matches. If not, PendingMatch, no possible matches.
6. **Parent match:** a parent (name or email) matches a candidate that also matches on name or DOB.
   - 6a. Exactly one such candidate, and no other candidate is Medium or High: Folded, update the case. If it clashes: Conflict, list the candidate.
   - 6b. More than one such candidate, or one such candidate and another that is Medium or High: Conflict, list those candidates.
   - 6c. No parent match: go to step 7 if there are several candidates, otherwise step 8.
7. **Several candidates:**
   - 7a. Exactly one High, the rest Low: Folded, update the case. If it clashes: Conflict, list the candidate.
   - 7b. Two or more Low, no Medium or High: PendingMatch, list candidates.
   - 7c. Two or more Medium, no High: Conflict, list candidates, add conflict.
   - 7d. One Medium with the rest Low: Folded to the Medium case. If it clashes: Conflict, list the candidate.
   - 7e. Any other combination (two or more High, or High with Medium): Conflict, list candidates, add conflict.
8. **Single candidate, or best candidate after step 7:**
   - 8a. Low: PendingMatch, list candidates.
   - 8b. Medium or High: Folded, update the case with the band. If it clashes: Conflict, list the candidate.

## Flow

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 320, "htmlLabels": true}}}%%
flowchart TD
    START(["Email processed: child extracted"]) --> R1{"1. Children extracted?"}
    R1 -- No --> DISC["1. Discard email, log reason"]
    R1 -- Yes --> R2["2. Find candidate cases"]
    R2 --> R2Q{"Candidates found?"}

    R2Q -- No --> R3{"3. Strong ID and name present?"}
    R3 -- Yes --> R3A["3a. Create case, Folded"]
    R3 -- No --> R3B["3b. PendingMatch, no possible matches"]

    R2Q -- Yes --> R4{"4. Strong ID on email?"}
    R4 -- Yes --> R5{"5. Candidates that share a strong ID,<br/>or have the same name and DOB?"}
    R5 -- "More than one, or a clash" --> R5A["5a. Conflict, list candidates"]
    R5 -- "One, no clash" --> R5B["5b. Folded, update case"]
    R5 -- "None: 5c, check steps 6 to 8" --> R6
    R4 -- No --> R6

    R6{"6. Parent matches a candidate<br/>that also matches name or DOB?"}
    R6 -- Yes --> R6Q{"Exactly one such candidate,<br/>and no other Medium or High?"}
    R6Q -- Yes --> R6A["6a. Folded to that candidate<br/>(Conflict if it clashes)"]
    R6Q -- No --> R6B["6b. Conflict, list candidates"]
    R6 -- No --> R6C{"6c. Several candidates?"}
    R6C -- Yes --> R7
    R6C -- No --> R8

    R7{"7. Exactly one High, rest Low?"}
    R7 -- Yes --> R7A["7a. Folded to the High case<br/>(Conflict if it clashes)"]
    R7 -- No --> R7B{"Exactly one Medium, rest Low?"}
    R7B -- Yes --> R7D["7d. Folded to the Medium case<br/>(Conflict if it clashes)"]
    R7B -- No --> R7C{"Two or more Low, no Medium or High?"}
    R7C -- Yes --> R7S{"5c. Strong ID on email?"}
    R7S -- No --> R7BP["7b. PendingMatch, list candidates"]
    R7S -- Yes --> R5CN
    R7C -- No --> R7M{"Two or more Medium, no High?"}
    R7M -- Yes --> R7CC["7c. Conflict, list candidates"]
    R7M -- No --> R7E["7e. Conflict, list candidates"]

    R8{"8. Best candidate band?"}
    R8 -- Low --> R8S{"5c. Strong ID on email?"}
    R8S -- No --> R8A["8a. PendingMatch, list candidates"]
    R8S -- Yes --> R5CN
    R8 -- "Medium or High" --> R8B["8b. Folded, update case with band<br/>(Conflict if it clashes)"]

    R5CN{"5c. Name present?"}
    R5CN -- Yes --> R5C["5c. Create case, Folded"]
    R5CN -- No --> R5CP["5c. PendingMatch, no possible matches"]
```

## Coverage

| Rule | Examples |
|---|---|
| 1 | Scenarios "Email with no child information is discarded with a rationale" and "An out-of-office reply is discarded with its rationale" |
| 3a | spec-c-1, spec-c-2, spec-c-3 (creation outline) |
| 3b | spec-f-no-evidence, spec-f-different-name-different-dob, scenario "Email with child information extracted but not enough to create a case" |
| 5a | spec-t-nhs-and-name-dob, spec-s-nhs-conflict, spec-s-dfe-conflict, spec-s-mosaic-conflict, spec-s-synergy-attribute-conflict, spec-s-competing-ids, spec-s-same-case-two-ids, spec-s-competing-dob-ids, spec-s-exact-name-wrong-dob, spec-s-exact-name-competing-ids, spec-i-nhs-synergy-differs, spec-i-nhs-dfe-differs, spec-i-nhs-mosaic-differs, spec-i-dfe-nhs-differs, spec-i-synergy-nhs-differs, spec-i-mosaic-nhs-differs, spec-i-nhs-dob-differs, spec-i-nhs-two-ids-differ, spec-i-ids-two-cases, scenario 12 "Email with three children keeps each child's outcome separate" (child 3, Tara Quinn) |
| 5b | spec-t-new-id-name-dob, spec-s-nhs-fold, spec-s-dfe-fold, spec-s-mosaic-fold, spec-s-synergy-attribute-fold, spec-s-nhs-jones-fold, spec-s-dfe-jones-fold, spec-i-missing-id-folds |
| 5c | spec-r-new-id-low-name, spec-t-diff-nhs-name-only, spec-t-unknown-id-no-name |
| 6a | spec-t-parent-dob-differs (clash), spec-l-diff-nhs, spec-l-diff-mosaic, spec-l-diff-dfe, spec-l-diff-synergy, spec-l-diff-nhs-parent (clash: through 5c, the ID differs), spec-l-name-parent-email, spec-l-name-parent-name, spec-l-name-parent-only, spec-l-name-initials-parent, spec-l-dob-parent-email, spec-l-dob-parent-name |
| 6b | spec-t-parent-and-medium, spec-t-two-parent-matches |
| 6c | spec-l-name-other-parent, spec-l-dob-other-name, spec-l-dob-no-name, scenario 12 (child 1, Ella Frame; child 2, Ben Moss) |
| 7a | **Not covered** |
| 7b | spec-f-other-name-dob, spec-f-dob-only |
| 7c | **Not covered** |
| 7d | scenario-5-fuzzy-name-possible-matches, spec-f-fredd-dob, spec-f-fred-dob, spec-f-frederick-dob, spec-f-jones-dob, spec-f-fred-initial-dob, spec-f-jones-initial-dob, spec-f-exact-fred-dob, spec-f-exact-jones-dob, spec-f-full-lowercase-dob, spec-f-different-surname-dob, spec-f-fuzzy-first-name-dob |
| 7e | spec-t-high-and-medium |
| 8a | spec-t-parent-needs, spec-f-fuzzy-name-only, spec-f-fredd-name-only, spec-f-jones-name-only, spec-f-full-name-only, spec-f-jones-full-only, spec-f-different-dob, spec-f-full-lowercase-only, spec-l-name-other-parent, spec-l-dob-other-name, spec-l-dob-no-name, scenario 12 (child 2, Ben Moss, Low 3) |
| 8b | spec-r-single-high (single High), spec-t-address-dob-differs (clash), scenario 12 (child 1, Ella Frame, Medium 12, single candidate). Medium cases in scenario 5 fold through 7d. |

Rules 2 and 4 are routing steps and are exercised by every example that reaches them.

## Re-matching earlier emails after a case is created

When rule 3a creates a case, each earlier email with a PendingMatch child is checked again. Only that new case is a candidate. Other cases are never listed. Emails with Folded, Conflict or Discarded children are not checked.

Each child is judged on its own, using rules 4 to 8. Attributes are copied onto the case, with the earlier email as source. Address and GP are not match evidence.

| Example (`scenario-13-pending-fold`) | Earlier child | Rule | Result |
|---|---|---|---|
| one-match, three-matches | Name and DOB match | 6c, 8 | Folded to new case |
| first-name-dob | First name and DOB match | 6c, 8 | Folded to new case |
| name-parent | Name and parent match, no DOB | 6a | Folded to new case |
| nhs-no-name | NHS number matches, no name | 5b | Folded to new case |
| low-matches | Name only, or DOB only | 8a | PendingMatch, new case listed |
| had-low-match | New case Medium, earlier Low match to another case | 7d | Folded to new case, Low match dropped |
| mixed, two-children | Mixed matches within one email | Per child | Matching children fold, others stay PendingMatch |
| none-relevant, other-case-only | Matches only another case | 3b | PendingMatch, no possible matches |
| not-pending | Email already Folded, Conflict or Discarded | Not re-checked | Unchanged |
| both-cases | Name and DOB match, address and GP match another case | 8 | Folded to new case, address and GP added |
| new-information, older-changed, newer-changed | Name and DOB match, new or different attributes | 8 | Folded to new case, attributes kept side by side, no conflict |

Coverage for this section is scenario 13 only.

## Open points

- **Conflict between an earlier email and the new case:** not defined. Scenario 13 has no example.
- **Attribute conflicts:** same-type attributes with different values are kept side by side. No rule defines a conflict for them, and the date of the email does not change the result.
- **Scores:** the weights are now listed under Score bands (agreed 27 November 2026). Scenario 13 asserts exact scores (Low 5 and Low 7) in `possibleCaseMatches`.
- **7a, 7c:** no example.
- **Conflicts on the case (Coverage Review A5):** for a Conflict from steps 6 to 8 (6a or 6b, 7a, 7c, 7d, 7e, 8b), the code lists the candidates on the email but does not add a conflict to the case. Scenario 8 (a different NHS number, with only the name and parent matching) is the same. To revisit now that the rules are updated.
- **Initials only (Coverage Review B8):** an email child such as "O. Hughes" should fold when no other case has the same name (agreed 27 November 2026). The code gives PendingMatch with no possible matches, so this needs a code change and has no test yet.
