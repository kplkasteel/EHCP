# Specs data fixtures: manual verification guide

This folder holds the JSON fixtures the `GetEmail.feature` scenarios load. This README lets you check each example by hand: compare the AI-extracted child with the seeded case, then follow the rule path to the expected result.

Rules are in [`tests/MATCHING-RULES.md`](../../MATCHING-RULES.md). Rule IDs in the tables below (for example `6a`, `7d`) match that file.

## How to verify an example

1. Find the example in the tables below.
2. Read the AI-extracted child. Blank Examples columns are omitted.
3. Compare it with the seeded case(s) listed for that scenario.
4. Follow the rule path from step 2 of the rules file. Each step is a rule ID.
5. Check the result matches the expected status, matched case and possible matches.

Values in the AI column come from the feature file's Examples table, not from the `ai-extract` JSON templates. Blank fields are not shown.

## Scenario summary

| Scenario | Feature section | Examples | Seeded cases | Fixtures |
|---|---|---|---|---|
| Retrieval, cross-mailbox, not found | Retrieve email | 4 | none | none (endpoint only) |
| 1 Single child, not enough for a case | Email with child information extracted but not enough to create a case | 1 | none | `scenario-1-single-child-*` |
| 3 No child extracted | Email with no child information is discarded | 1 | none | `scenario-3-no-child-*` |
| 4 Out-of-office reply | An out-of-office reply is discarded | 1 | none | `scenario-4-out-of-office-*` |
| Creation | Email with child information extracted and enough information should create a case | 6 | none (`case-creation-data.json` is empty) | `case-creation-*` (tokenised) |
| 5 Fuzzy names and date of birth | Email with a fuzzy-matching child folds on a Medium or High score and lists Low possible matches | 23 | Fred Bloggs, Jones Smith | `scenario-5-fuzzy-name-possible-matches-*` |
| 6 Strong identifiers | Strong identifier matching folds a case or returns scored conflicts | 15 | Fred Bloggs, Jones Smith | same as scenario 5 |
| 7 Parent match | Email with a fuzzy-matching child folds on a parent match and stays pending without one | 5 | Oliver Hughes, Amelia Khan | `scenario-7-low-match-relationships-*` |
| 8 Identifier differs | Email with a child whose identifier differs from the matched case is a conflict | 5 | Isla Patel, Ivy Chen | `scenario-8-low-match-identifier-mismatch-*` |
| 9 Date of birth | Email with a child matching on date of birth folds on a parent match and stays pending without one | 4 | Noah Williams, Zara Ahmed | `scenario-9-low-match-dob-*` |
| 10 Identifier conflicts (US-0008) | Email with a child whose identifiers conflict with existing cases lists the matching cases and flags each one | 10 | Ethan Clarke, Mia Roberts, Zoe Ward, Ava Turner | `scenario-10-identifier-conflict-*` |
| 11 Identifier fold (US-0007) | Email with a child matching an existing case without conflicts folds and adds new information to the case | 13 | Ruby Evans, Iris Webb, Nora Field, Omar Sadiq, Leo Grant | `scenario-11-identifier-fold-*` |
| 11 Changed information (US-0007) | Email with a child matching an existing case without conflicts folds and keeps both the old and the changed information | 18 | Freya Nolan, Hugo Marsh, Lena Frost | `scenario-11-changed-information-*` (email, queue and AI files shared with identifier fold) |
| 12 Multiple children (US-0010) | Email with three children keeps each child's outcome separate | 1 | Ella Frame, Ben Carver, Tara Quinn, Max Doyle | `scenario-12-multi-child-*` |
| 13 Earlier pending emails (US-0009) | Earlier pending emails matching a newly created case fold into it | 16 | Owen Price, Rosa Hart | `scenario-13-pending-fold-*` |
| 14 One possible case | Email with a child that has one possible case is created or folded by the matching rules | 2 | Harry Stone, Ruth Ellis | `scenario-14-single-candidate-*` |
| 15 Agreed matching rules | Email with a child is folded or given a new case under the agreed matching rules | 2 | Amber Lane, Bella Ford, Zoe Quill | `scenario-15-agreed-rules-*` |
| 15 Agreed matching rules | Email with a child is given Conflict or PendingMatch under the agreed matching rules | 8 | Cole, Dale, Moore, Hart, Holt, Reed, Kerr and Lowe families, Zoe Quill | `scenario-15-agreed-rules-*` |

`scenario-6-no-dob-match-possible-matches-*` exists here but no scenario in `GetEmail.feature` uses it. Treat it as unused until it is either wired in or removed.

## Seeded cases

Scenarios 5 and 6 seed the same two cases. Scenarios 7, 8 and 9 each seed their own pair: a case the child should match and a case that must not match. Scenario 10 seeds four cases, and its table gives each one's role.

### Scenario 5 and 6 cases (`scenario-5-fuzzy-name-possible-matches-cases.json`)

| Case | Name | DOB | NHS | DfE | Mosaic | Synergy | Parent |
|---|---|---|---|---|---|---|---|
| `spec-case-fred-bloggs` | Fred Bloggs | 2020-03-01 | 123 456 7890 | D-20001 | M-10001 | S-1234567 | none |
| `spec-case-jones-smith` | Jones Smith | 2020-03-01 | 456 789 0123 | D-20002 | M-10002 | S-7654321 | none |

### Scenario 7 cases

| Case | Name | DOB | NHS | DfE | Mosaic | Synergy | Parent | Role |
|---|---|---|---|---|---|---|---|---|
| `spec-case-oliver-hughes` | Oliver Hughes | 2018-06-12 | 222 333 4445 | D-30001 | M-20001 | S-2223334 | Grace Hughes, grace.hughes@example.com | should match |
| `spec-case-amelia-khan` | Amelia Khan | 2018-06-12 | 222 333 5556 | D-30002 | M-20002 | S-2223335 | Sara Khan, sara.khan@example.com | must not match |

### Scenario 8 cases

| Case | Name | DOB | NHS | DfE | Mosaic | Synergy | Parent | Role |
|---|---|---|---|---|---|---|---|---|
| `spec-case-isla-patel` | Isla Patel | 2017-09-23 | 333 444 5556 | D-40001 | M-30001 | S-3334445 | Raj Patel, raj.patel@example.com | should match |
| `spec-case-ivy-chen` | Ivy Chen | 2017-09-23 | 333 444 6667 | D-40002 | M-30002 | S-3334446 | Lin Chen, lin.chen@example.com | must not match |

### Scenario 9 cases

| Case | Name | DOB | NHS | DfE | Mosaic | Synergy | Parent | Role |
|---|---|---|---|---|---|---|---|---|
| `spec-case-noah-williams` | Noah Williams | 2019-05-05 | 444 555 6667 | D-50001 | M-40001 | S-4445556 | Emma Williams, emma.williams@example.com | should match |
| `spec-case-zara-ahmed` | Zara Ahmed | 2016-01-20 | 444 555 7778 | D-50002 | M-40002 | S-4445557 | Omar Ahmed, omar.ahmed@example.com | must not match |

### Scenario 10 cases

| Case | Name | DOB | NHS | DfE | Mosaic | Synergy | Parent | Role |
|---|---|---|---|---|---|---|---|---|
| `spec-case-ethan-clarke` | Ethan Clarke | 2016-04-10 | 555 666 7778 | D-60001 | M-50001 | S-5556667 | Laura Clarke, laura.clarke@example.com | conflicts in every conflict example |
| `spec-case-mia-roberts` | Mia Roberts | 2015-11-02 | 555 666 8889 | D-60002 | M-50002 | S-5556668 | Dan Roberts, dan.roberts@example.com | conflicts only when the email carries her DfE ID |
| `spec-case-zoe-ward` | Zoe Ward | 2017-01-30 | 555 666 9990 | D-60003 | M-50003 | S-5556669 | Kim Ward, kim.ward@example.com | must never get a conflict |
| `spec-case-ava-turner` | Ava Turner | 2016-08-15 | 555 666 1112 | none | none | none | Paul Turner, paul.turner@example.com | holds only an NHS number, so a new Synergy ID is not a conflict |

### Scenario 11 cases

| Case | Name | DOB | NHS | DfE | Mosaic | Synergy | Other | Parent | Role |
|---|---|---|---|---|---|---|---|---|---|
| `spec-case-ruby-evans` | Ruby Evans | none | 666 777 8889 | none | M-60001 | S-6667778 | GP Dr Shah; one earlier email | Tom Evans, tom.evans@example.com | main fold case |
| `spec-case-iris-webb` | Iris Webb | 2013-12-05 | none | none | M-60004 | S-6667781 | none | Carl Webb, carl.webb@example.com | has no NHS number |
| `spec-case-nora-field` | Nora Field | 2014-06-20 | 777 888 1112 | D-70003 | none | none | address 1 Oak Road; GP Dr Lane; sibling Max Field | Ann Field, ann.field@example.com | shares a DOB with Omar |
| `spec-case-omar-sadiq` | Omar Sadiq | 2014-06-20 | 777 888 2223 | D-70004 | none | none | none | Hana Sadiq, hana.sadiq@example.com | must never change |
| `spec-case-leo-grant` | Leo Grant | 2015-03-08 | 666 777 9990 | D-70005 | M-60005 | S-6667780 | none | Nina Grant, nina.grant@example.com | must never change |

### Scenario 11 changed information cases

| Case | Name | DOB | NHS | From the 2026-10-01 email | From the 2026-12-01 email | Role |
|---|---|---|---|---|---|---|
| `spec-case-freya-nolan` | Freya Nolan | 2014-09-02 | 555 666 7771 | DfE D-80001; school Oakfield Primary; address 1 Elm Road; GP Dr Shah; parent Paula Nolan, paula.old@example.com, 07700 900101 | none | older than the email |
| `spec-case-hugo-marsh` | Hugo Marsh | 2013-04-17 | 555 666 7782 | DfE D-80002; GP Dr Lane | school Hillside Academy; parent Rita Marsh, rita.new@example.com, 07700 900202 | partly newer than the email |
| `spec-case-lena-frost` | Lena Frost | 2012-11-23 | 555 666 7793 | none | none | must never change |

### Scenario 12 cases

| Case | Name | DOB | NHS | DfE | GP | Parent | Role |
|---|---|---|---|---|---|---|---|
| `spec-case-ella-frame` | Ella Frame | 2015-02-11 | 888 111 2223 | D-90001 | Dr Rowe | Joan Frame, joan.frame@example.com | child 1 folds into it |
| `spec-case-ben-carver` | Ben Carver | 2016-05-22 | 888 111 3334 | D-90002 | Dr Pike | Lucy Carver, lucy.carver@example.com | possible match for child 2, must not change |
| `spec-case-tara-quinn` | Tara Quinn | 2014-09-03 | 888 111 4445 | D-90003 | none | Neil Quinn, neil.quinn@example.com | child 3 conflicts with it |
| `spec-case-max-doyle` | Max Doyle | 2013-07-14 | 888 111 5556 | D-90004 | none | Rose Doyle, rose.doyle@example.com | must not change |

### Scenario 13 cases

| Case | Name | DOB | NHS | DfE | Other | Parent | Role |
|---|---|---|---|---|---|---|---|
| `spec-case-owen-price` | Owen Price | 2012-10-10 | 999 222 2224 | D-95002 | none | Gwen Price, gwen.price@example.com | must never change |
| `spec-case-rosa-hart` | Rosa Hart | 2014-01-09 | 999 222 3335 | D-95003 | address 5 Mill Lane; GP Dr Pike | Dawn Hart, dawn.hart@example.com | same first name as the created case, must never change |

### Scenario 14 cases

| Case | Name | DOB | NHS | IDs | Other | Parent | Role |
|---|---|---|---|---|---|---|---|
| `spec-case-harry-stone` | Harry Stone | 2015-04-18 | 121 212 3434 | Mosaic M-71001, no DfE | address 4 Park Lane; GP Dr Moss; sibling Lily Stone | Kate Stone, kate.stone@example.com | the only possible case in every example |
| `spec-case-ruth-ellis` | Ruth Ellis | 2012-02-02 | 121 212 5656 | DfE D-71002, Mosaic M-71002 | none | Paul Ellis, paul.ellis@example.com | must never change |

### Scenario 15 cases

| Case | Name | DOB | NHS | IDs | Other | Parent | Role |
|---|---|---|---|---|---|---|---|
| `spec-case-zoe-quill` | Zoe Quill | 2009-09-09 | 131 313 0099 | DfE D-81099 | none | Yan Quill, yan.quill@example.com | must never change |
| `spec-case-amber-lane` | Amber Lane | 2014-03-01 | 131 313 0001 | no DfE | none | none | A1 fold target |
| `spec-case-bella-ford` | Bella Ford | 2014-03-02 | 131 313 0002 | none | none | none | A8, must not change |
| `spec-case-callie-cole` | Callie Cole | none | 131 313 0031 | none | none | Dana Cole, dana.cole@example.com | A2 parent match |
| `spec-case-calvin-cole` | Calvin Cole | 2014-03-03 | 131 313 0032 | none | none | none | A2 Medium |
| `spec-case-dominic-dale` | Dominic Dale | 2014-03-04 | 131 313 0041 | none | none | Erin Dale, erin.dale@example.com | A3 |
| `spec-case-dominique-dale` | Dominique Dale | 2012-01-04 | 131 313 0042 | none | none | Erin Dale, erin.dale@example.com | A3 |
| `spec-case-ethan-moore` | Ethan Moore | 2014-03-05 | 131 313 0005 | none | none | Faye Moore, faye.moore@example.com | A4 |
| `spec-case-finn-hart` | Finn Hart | 2014-03-07 | 131 313 0071 | none | address 7 Elm Road; GP Dr Lee; sibling Ava Hart | none | A7 High |
| `spec-case-finn-hart-2` | Finn Hart | 2014-03-07 | 131 313 0072 | none | none | none | A7 Medium |
| `spec-case-gary-holt` | Gary Holt | 2014-03-08 | 131 313 0008 | none | none | none | A9 NHS match |
| `spec-case-gary-holt-2` | Gary Holt | 2014-03-08 | none | none | none | none | A9 name and DOB match |
| `spec-case-hugo-reed` | Hugo Reed | 2014-03-10 | 131 313 0010 | none | address 10 Oak Road | none | A10 |
| `spec-case-isla-kerr` | Isla Kerr | 2014-03-11 | none | none | none | none | B7 DOB match |
| `spec-case-jack-lowe` | Jack Lowe | 2014-03-12 | 131 313 0012 | none | parentNeeds Needs an interpreter | none | B12 |

## Retrieval, discard and single child

No seeded cases. Retrieval rows test the endpoint only.

| Example | AI-extracted child | Expected | Rule path |
|---|---|---|---|
| Retrieve `spec-email-001` | none | Retrieved, status Unprocessed | none |
| Retrieve `spec-email-002` | none | Retrieved, status Processed | none |
| Cross-mailbox `spec-email-005` | none | Not found in shared-2 | none |
| Not present `spec-email-006` | none | Not found | none |
| Scenario 1 single child | Name Alex Example; DOB 2016-03-14 | PendingMatch, no matched case, no possible matches | 3, 3b |
| Scenario 3 no child | none | Discarded: "No child information was extracted from the email." | 1 |
| Scenario 4 out-of-office | none | Discarded: "Out of office reply." | 1 |

## Creation

No seeded cases. Each example has a strong ID and a name, so the flow creates a case.

| Example | AI-extracted child | Expected | Rule path |
|---|---|---|---|
| `spec-c-1` | Name Alex Example; NHS 987 654 3210; DOB 2016-03-14 | Folded to a new case, possible matches none | 3, 3a |
| `spec-c-1` | Name Alex Example; NHS 987 654 3210 | Folded to a new case, possible matches none | 3, 3a |
| `spec-c-2` | Name Alex Example; DfE D-20001 | Folded to a new case, possible matches none | 3, 3a |
| `spec-c-3` | Name Alex; Mosaic M-10001; DfE D-20001 | Folded to a new case, possible matches none | 3, 3a |
| `spec-c-3` | Name Alex; Mosaic M-10001 | Folded to a new case, possible matches none | 3, 3a |
| `spec-c-3` | Name Alex Example; Synergy S-1234567 | Folded to a new case, possible matches none | 3, 3a |

## Scenario 5: fuzzy names and date of birth

Seeded: Fred Bloggs and Jones Smith. Neither has a parent, so the flow takes the no-parent route (rule 6c).

| Example | AI-extracted child | Expected | Rule path |
|---|---|---|---|
| `scenario-5-fuzzy-name-possible-matches` | Name Freddy; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` (Medium 10 beats Jones Low 7) | 4, 6c, 7d |
| `spec-f-fredd-dob` | Name Fredd; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` | 4, 6c, 7d |
| `spec-f-fred-dob` | Name Fred; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` | 4, 6c, 7d |
| `spec-f-frederick-dob` | Name Frederick; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` | 4, 6c, 7d |
| `spec-f-jones-dob` | Name Jones; DOB 2020-03-01 | Folded to `spec-case-jones-smith` (Medium 10 beats Fred Low 7) | 4, 6c, 7d |
| `spec-f-other-name-dob` | Name Martha; DOB 2020-03-01 | PendingMatch; Fred Low 7, Jones Low 7 | 4, 6c, 7b |
| `spec-f-dob-only` | No name; DOB 2020-03-01 | PendingMatch; Fred Low 7, Jones Low 7 | 4, 6c, 7b |
| `spec-f-fred-initial-dob` | Name F. Bloggs; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` | 4, 6c, 7d |
| `spec-f-jones-initial-dob` | Name J. Smith; DOB 2020-03-01 | Folded to `spec-case-jones-smith` | 4, 6c, 7d |
| `spec-f-fuzzy-name-only` | Name Freddy | PendingMatch; Fred Low 3 | 4, 6c, 8a |
| `spec-f-fredd-name-only` | Name Fredd | PendingMatch; Fred Low 3 | 4, 6c, 8a |
| `spec-f-jones-name-only` | Name Jones | PendingMatch; Jones Low 3 | 4, 6c, 8a |
| `spec-f-full-name-only` | Name Fred Bloggs | PendingMatch; Fred Low 5 | 4, 6c, 8a |
| `spec-f-jones-full-only` | Name Jones Smith | PendingMatch; Jones Low 5 | 4, 6c, 8a |
| `spec-f-exact-fred-dob` | Name Fred Bloggs; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` (Medium 12 beats Jones Low 7) | 4, 6c, 7d |
| `spec-f-exact-jones-dob` | Name Jones Smith; DOB 2020-03-01 | Folded to `spec-case-jones-smith` (Medium 12 beats Fred Low 7) | 4, 6c, 7d |
| `spec-f-no-evidence` | none | PendingMatch, no possible matches | 3, 3b |
| `spec-f-different-dob` | Name Fredster; DOB 2021-03-01 | PendingMatch; Fred Low 3 | 4, 6c, 8a |
| `spec-f-full-lowercase-only` | Name fReD bLoGgS | PendingMatch; Fred Low 5 | 4, 6c, 8a |
| `spec-f-full-lowercase-dob` | Name fReD bLoGgS; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` (Medium 12 beats Jones Low 7) | 4, 6c, 7d |
| `spec-f-different-surname-dob` | Name Fred Harper; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` (Medium 10 beats Jones Low 7) | 4, 6c, 7d |
| `spec-f-fuzzy-first-name-dob` | Name Freddy Bloggs; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` (Medium 10 beats Jones Low 7) | 4, 6c, 7d |
| `spec-f-different-name-different-dob` | Name Tom; DOB 2019-03-01 | PendingMatch, no possible matches | 3, 3b |

## Scenario 6: strong identifiers

Seeded: Fred Bloggs and Jones Smith. Every example has a strong ID, so it goes through step 5.

| Example | AI-extracted child | Expected | Rule path |
|---|---|---|---|
| `spec-s-nhs-fold` | Name Fred Bloggs; NHS 123 456 7890; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` | 4, 5, 5b |
| `spec-s-dfe-fold` | Name Fred Bloggs; DfE D-20001; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` | 4, 5, 5b |
| `spec-s-mosaic-fold` | Name Fred Bloggs; Mosaic M-10001; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` | 4, 5, 5b |
| `spec-s-synergy-attribute-fold` | Name Fred Bloggs; Synergy S-1234567; DOB 2020-03-01 | Folded to `spec-case-fred-bloggs` | 4, 5, 5b |
| `spec-s-nhs-jones-fold` | Name Jones Smith; NHS 456 789 0123 | Folded to `spec-case-jones-smith` | 4, 5, 5b |
| `spec-s-dfe-jones-fold` | Name Jones Smith; DfE D-20002 | Folded to `spec-case-jones-smith` | 4, 5, 5b |
| `spec-s-nhs-conflict` | Name Alice; NHS 123 456 7890; DOB 2021-03-01 | Conflict; Fred Medium 10 | 4, 5, 5a |
| `spec-s-dfe-conflict` | Name Alice; DfE D-20001; DOB 2021-03-01 | Conflict; Fred Medium 10 | 4, 5, 5a |
| `spec-s-mosaic-conflict` | Name Alice; Mosaic M-10001; DOB 2021-03-01 | Conflict; Fred Medium 10 | 4, 5, 5a |
| `spec-s-synergy-attribute-conflict` | Name Alice; Synergy S-1234567; DOB 2021-03-01 | Conflict; Fred Medium 10 | 4, 5, 5a |
| `spec-s-competing-ids` | Name Alice; NHS 123 456 7890 (Fred); DfE D-20002 (Jones) | Conflict; Fred Medium 10, Jones Medium 10 | 4, 5, 5a |
| `spec-s-same-case-two-ids` | Name Alice; NHS 123 456 7890; DfE D-20001; DOB 2021-03-01 | Conflict; Fred High 20 | 4, 5, 5a |
| `spec-s-competing-dob-ids` | Name Alice; NHS 123 456 7890 (Fred); DfE D-20002 (Jones); DOB 2020-03-01 | Conflict; Fred Medium 17, Jones Medium 17 | 4, 5, 5a |
| `spec-s-exact-name-wrong-dob` | Name Fred Bloggs; NHS 123 456 7890; DOB 2021-03-01 | Conflict; Fred Medium 15 | 4, 5, 5a |
| `spec-s-exact-name-competing-ids` | Name Fred Bloggs; NHS 123 456 7890 (Fred); DfE D-20002 (Jones); DOB 2020-03-01 | Conflict; Fred High 22, Jones Medium 17 | 4, 5, 5a |

## Scenario 7: parent match

Seeded: Oliver Hughes (should match), Amelia Khan (must not match). Parent is the child's extracted parent, not the email sender.

| Example | AI-extracted child | Expected | Rule path |
|---|---|---|---|
| `spec-l-name-parent-email` | Name Oli; parent Grace Hughes, grace.hughes@example.com | Folded to `spec-case-oliver-hughes` | 4, 6, 6a |
| `spec-l-name-parent-name` | Name Oliver; parent Grace Hughes, other@example.com | Folded to `spec-case-oliver-hughes` | 4, 6, 6a |
| `spec-l-name-parent-only` | Name Oli; parent Mark Hughes, grace.hughes@example.com | Folded to `spec-case-oliver-hughes` | 4, 6, 6a |
| `spec-l-name-initials-parent` | Name Oliver H; parent Grace Hughes, other@example.com | Folded to `spec-case-oliver-hughes` | 4, 6, 6a |
| `spec-l-name-other-parent` | Name Oli; parent Sara Khan, sara.khan@example.com | PendingMatch; Oliver Low 3. Sara Khan's case (Amelia) does not match on name or DOB, so no fold. | 4, 6, 6c, 8a |

## Scenario 8: identifier differs from the seeded case

Seeded: Isla Patel. Every example has a strong ID that differs from Isla's value of the same type, and the name and parent match Isla.

| Example | AI-extracted child | Expected | Rule path |
|---|---|---|---|
| `spec-l-diff-nhs` | Name Isla; NHS 999 888 7776; parent Raj Patel, raj.patel@example.com | Conflict; Isla Patel Low 7 | 4, 5, 5a |
| `spec-l-diff-mosaic` | Name Isla; Mosaic M-39999; parent Raj Patel, raj.patel@example.com | Conflict; Isla Patel Low 7 | 4, 5, 5a |
| `spec-l-diff-dfe` | Name Isla; DfE D-49999; parent Raj Patel, raj.patel@example.com | Conflict; Isla Patel Low 7 | 4, 5, 5a |
| `spec-l-diff-synergy` | Name Isla; Synergy S-3999999; parent Raj Patel, raj.patel@example.com | Conflict; Isla Patel Low 7 | 4, 5, 5a |
| `spec-l-diff-nhs-parent` | Name Isla; NHS 999 888 7776; parent Raj Patel, other@example.com | Conflict; Isla Patel Low 5 | 4, 5, 5a |

## Scenario 9: date of birth

Seeded: Noah Williams (should match), Zara Ahmed (must not match). Date of birth 2019-05-05 matches Noah.

| Example | AI-extracted child | Expected | Rule path |
|---|---|---|---|
| `spec-l-dob-other-name` | Name Leo; DOB 2019-05-05; no parent | PendingMatch; Noah Low 7 | 4, 6c, 8a |
| `spec-l-dob-no-name` | No name; DOB 2019-05-05; no parent | PendingMatch; Noah Low 7 | 4, 6c, 8a |
| `spec-l-dob-parent-email` | Name Leo; DOB 2019-05-05; parent Kate Brown, emma.williams@example.com | Folded to `spec-case-noah-williams` | 4, 6, 6a |
| `spec-l-dob-parent-name` | Name Leo; DOB 2019-05-05; parent Emma Williams, other@example.com | Folded to `spec-case-noah-williams` | 4, 6, 6a |

## Scenario 10: identifier conflicts (US-0008)

Seeded: Ethan Clarke, Mia Roberts, Zoe Ward and Ava Turner. A strong ID matches a case, but another ID of the same type or the date of birth differs. The child is Conflict, the matching cases are listed, and a conflict is added to every matching case, never to the email. An ID type the case does not hold is not a conflict, so the last example folds.

Every conflict example uses the name Ethan Clarke, parent Laura Clarke, laura.clarke@example.com, and DOB 2016-04-10 unless shown. Zoe Ward gets no conflict in any example.

| Example | AI-extracted child | Expected | Conflict added to case | Rule path |
|---|---|---|---|---|
| `spec-i-nhs-synergy-differs` | NHS 555 666 7778; Synergy S-9999999 | Conflict; Ethan High 26 | Ethan: High, "NHS number matches; Synergy ID does not match" | 4, 5, 5a |
| `spec-i-nhs-dfe-differs` | NHS 555 666 7778; DfE D-69999 | Conflict; Ethan High 26 | Ethan: High, "NHS number matches; DfE ID does not match" | 4, 5, 5a |
| `spec-i-nhs-mosaic-differs` | NHS 555 666 7778; Mosaic M-59999 | Conflict; Ethan High 26 | Ethan: High, "NHS number matches; Mosaic ID does not match" | 4, 5, 5a |
| `spec-i-dfe-nhs-differs` | NHS 999 999 9999; DfE D-60001 | Conflict; Ethan High 26 | Ethan: High, "DfE ID matches; NHS number does not match" | 4, 5, 5a |
| `spec-i-synergy-nhs-differs` | NHS 999 999 9999; Synergy S-5556667 | Conflict; Ethan High 26 | Ethan: High, "Synergy ID matches; NHS number does not match" | 4, 5, 5a |
| `spec-i-mosaic-nhs-differs` | NHS 999 999 9999; Mosaic M-50001 | Conflict; Ethan High 26 | Ethan: High, "Mosaic ID matches; NHS number does not match" | 4, 5, 5a |
| `spec-i-nhs-dob-differs` | NHS 555 666 7778; DOB 2016-04-11 | Conflict; Ethan Medium 19 | Ethan: Medium, "NHS number matches; Date of birth does not match" | 4, 5, 5a |
| `spec-i-nhs-two-ids-differ` | NHS 555 666 7778; Synergy S-9999999; DfE D-69999 | Conflict; Ethan High 26 | Ethan: High, "NHS number matches; Synergy ID and DfE ID do not match" | 4, 5, 5a |
| `spec-i-ids-two-cases` | NHS 555 666 7778; DfE D-60002 (Mia's) | Conflict; Ethan High 26, Mia Medium 10 | Ethan: High, "NHS number matches; DfE ID does not match". Mia: Medium, "DfE ID matches; NHS number and Date of birth do not match" | 4, 5, 5a |
| `spec-i-missing-id-folds` | Name Ava Turner; NHS 555 666 1112; DOB 2016-08-15; Synergy S-5551112; parent Paul Turner, paul.turner@example.com | Folded to `spec-case-ava-turner` | none | 4, 5, 5b |

The conflict check reads each case from the API. `matchedOn` lists the strong IDs that match, then the strong IDs and date of birth that differ, using the names NHS number, Synergy ID, DfE ID, Mosaic ID and Date of birth. Names are never a conflict. The conflict's band is the band of that case's score.

## Scenario 11: identifier fold (US-0007)

Seeded: the five scenario 11 cases. Every example is Folded with no possible matches. The case after the fold is compared with `scenario-11-identifier-fold-<expectedCase>-expected-case.json`, and Leo Grant and Omar Sadiq must be unchanged. Added relationships and attributes carry the source email ID. Changed information is covered in the next section.

| Example | AI-extracted child | Folds into | Case change besides the email | Rule path |
|---|---|---|---|---|
| `spec-u-nhs` | Ruby's NHS | `spec-case-ruby-evans` | email added, nothing else changes | 4, 5, 5b |
| `spec-u-synergy` | Ruby's Synergy | `spec-case-ruby-evans` | email added, nothing else changes | 4, 5, 5b |
| `spec-u-mosaic` | Ruby's Mosaic | `spec-case-ruby-evans` | email added, nothing else changes | 4, 5, 5b |
| `spec-u-new-dob` | Ruby's NHS; DOB 2015-07-19 | `spec-case-ruby-evans` | DOB filled in | 4, 5, 5b |
| `spec-u-new-parent` | Ruby's NHS; parents Tom Evans and Megan Evans | `spec-case-ruby-evans` | Megan added, Tom not added twice | 4, 5, 5b |
| `spec-u-new-attributes` | Ruby's NHS; DfE D-70001; school; GP Dr Shah | `spec-case-ruby-evans` | DfE and school added, GP not added twice | 4, 5, 5b |
| `spec-u-all-new` | Ruby's NHS and all of the new information above | `spec-case-ruby-evans` | all added once | 4, 5, 5b |
| `spec-u-fills-nhs` | Iris's Mosaic; NHS 666 777 1110 | `spec-case-iris-webb` | NHS number filled in | 4, 5, 5b |
| `spec-u-parent-match` | Name Ruby Evans; parent Tom Evans; school | `spec-case-ruby-evans` | school added | 4, 6, 6a |
| `spec-u-new-id-parent-match` | Name Ruby Evans; parent Tom Evans; DfE D-70001, held by no case | `spec-case-ruby-evans` | DfE added, no new case | 4, 5, 6, 6a |
| `spec-u-one-high` | Name Nora Field; DOB; address; GP; sibling; school (Nora High 21, Omar Low 7) | `spec-case-nora-field` | school added | 4, 6c, 7a |
| `spec-u-one-medium` | Name Nora Field; DOB; parent Joe Field (Nora Medium 12, Omar Low 7) | `spec-case-nora-field` | Joe added | 4, 6c, 7d |
| `spec-u-single-medium` | Name Iris Webb; DOB; school (Iris Medium 12) | `spec-case-iris-webb` | school added | 4, 6c, 8b |

## Scenario 11: changed information (US-0007)

The email is dated 2026-11-01 and every example is Folded. Information is never replaced, whichever email is newer: a different value is added next to the old one with its own source email ID. The date of a value is the date of that email, which is in the case's communications. A parent with a different email or phone is listed again, but blank details do not add a parent again. Fields on the root of the case, such as the name, stay as they were when the case was created.

| Example | Folds into | Case change |
|---|---|---|
| `spec-w-dfe` | `spec-case-freya-nolan` | email added only |
| `spec-w-same-information` | `spec-case-freya-nolan` | email added only, nothing added twice |
| `spec-w-new-school` | `spec-case-freya-nolan` | both schools kept |
| `spec-w-new-address-gp` | `spec-case-freya-nolan` | both addresses and both GPs kept |
| `spec-w-new-parent-email` | `spec-case-freya-nolan` | parent listed twice, old and new email |
| `spec-w-new-parent-phone` | `spec-case-freya-nolan` | parent listed twice, old and new phone |
| `spec-w-new-name` | `spec-case-freya-nolan` | email added only, name not changed |
| `spec-w-all-changed` | `spec-case-freya-nolan` | both schools, addresses, GPs and parent entries kept, name not changed |
| `spec-w-changed-and-new` | `spec-case-freya-nolan` | both schools kept, sibling added |
| `spec-w-left-out` | `spec-case-freya-nolan` | email added only, parent not listed again with blank details |
| `spec-w-left-out-phone` | `spec-case-freya-nolan` | email added only, parent not listed again with a blank phone |
| `spec-w-parent-match` | `spec-case-freya-nolan` | parent listed twice, old and new email (6a) |
| `spec-w-no-identifier` | `spec-case-freya-nolan` | both schools kept (8b, Medium 12) |
| `spec-w-older-school` | `spec-case-hugo-marsh` | both schools kept |
| `spec-w-older-parent` | `spec-case-hugo-marsh` | parent listed twice, both emails and phones |
| `spec-w-older-name` | `spec-case-hugo-marsh` | name kept |
| `spec-w-older-new-address` | `spec-case-hugo-marsh` | missing address added |
| `spec-w-older-and-newer` | `spec-case-hugo-marsh` | both schools and both GPs kept |

## Scenario 12: multiple children (US-0010)

One email holds three children and each gets its own outcome.

| Child | AI-extracted child | Result | Case change | Rule path |
|---|---|---|---|---|
| 1 | Name Ella Frame; DOB 2015-02-11; school Hillside Primary | Folded to `spec-case-ella-frame` (Medium 12) | email and school added | 4, 6c, 8b |
| 2 | Name Ben Moss; GP Dr Rowe | PendingMatch; Ben Carver Low 3 | none | 4, 6c, 8a |
| 3 | Name Tara Quinn; NHS 888 111 4445; DOB 2014-09-03; DfE D-99999; parent Neil Quinn | Conflict; Tara High 26 | one conflict: High, "NHS number matches; DfE ID does not match" | 4, 5, 5a |

Ben Moss has the same GP as Ella's case. GP adds to a score but does not find candidates, so Ella's case is listed for Ben only if one child's candidates are used for another.

## Scenario 13: earlier pending emails (US-0009)

The email that creates the case is the same in every example: Rosa Lindley, DOB 2016-06-18, NHS 999 222 1113, DfE D-95001, school Oakfield Primary, GP Dr Shah, parent Helen Lindley, dated 2026-11-01. The earlier emails are Processed and are seeded from `scenario-13-pending-fold-<earlierEmails>-emails.json`. After the case is created they must match `scenario-13-pending-fold-<earlierEmails>-expected-emails.json`, and the case must match `scenario-13-pending-fold-<expectedCase>-expected-case.json`. Each earlier email is compared only with the new case. Earlier emails are dated October 2026 unless shown. Their email IDs are the example's ID followed by `-p1`, `-p2` and so on.

| Example | Earlier emails | Result | Rule |
|---|---|---|---|
| `spec-p-one-match` | Rosa Lindley, DOB | p1 Folded (Medium 12) | 8b |
| `spec-p-three-matches` | three emails: Rosa Lindley, DOB | p1, p2, p3 Folded (Medium 12 each) | 8b |
| `spec-p-none-relevant` | Kit Dale; Mia Lindley; Owen Price, each with another DOB | none changes | none |
| `spec-p-mixed` | p1 Rosa Lindley, DOB; p2 Kit Dale; p3 Mia Lindley | p1 Folded, the others do not change | 8b |
| `spec-p-first-name-dob` | Rosa, DOB | p1 Folded (Medium 10), case name stays Rosa Lindley | 8b |
| `spec-p-name-parent` | Rosa Lindley, parent Helen Lindley, no DOB | p1 Folded (Low 9 with a parent match), parent not listed twice | 6a |
| `spec-p-nhs-no-name` | NHS 999 222 1113, no name | p1 Folded | 5b |
| `spec-p-low-matches` | p1 Rosa Lindley, DOB; p2 name only; p3 DOB only | p1 Folded; p2 PendingMatch, new case Low 5; p3 PendingMatch, new case Low 7 | 8b, 8a |
| `spec-p-had-low-match` | Rosa Lindley, DOB, listing Rosa Hart Low 3 | p1 Folded, list cleared | 8b |
| `spec-p-two-children` | one email: Kit Dale and Rosa Lindley, DOB | only Rosa Lindley Folded | 8b |
| `spec-p-not-pending` | p1 Rosa Lindley, DOB; p2 already Folded to Owen Price; p3 Conflict; p4 Discarded | p1 Folded, the others do not change | 8b |
| `spec-p-new-information` | Rosa Lindley, DOB; parents Helen and Joe Lindley; address; sibling; GP Dr Shah | p1 Folded; Joe, address and sibling added, Helen and GP not added twice | 8b |
| `spec-p-older-changed` | dated 2026-10-01: Rosa Lindley, DOB; school Hillside Academy; GP Dr Lane | p1 Folded; both schools and both GPs kept | 8b |
| `spec-p-newer-changed` | dated 2026-12-01: the same | p1 Folded; both schools and both GPs kept, newest email listed first | 8b |
| `spec-p-other-case-only` | p1 Rosa Lindley, DOB; p2 Owen Price, DOB (Medium 12 for Owen Price only) | p1 Folded, p2 does not change | 8b |
| `spec-p-both-cases` | Rosa Lindley, DOB; address 5 Mill Lane; GP Dr Pike (Medium 12 for the new case, Medium 10 for Rosa Hart) | p1 Folded to the new case | 8b |

The seeded cases must never change. Open item: conflicts between an earlier email and the new case are not covered until their rules are defined. Other mailboxes are not covered, because the test setup has one mailbox.

The step `the earlier emails should be retrieved matching "<file>"` compares every email in the file, and waits up to 10 seconds because earlier emails may be updated after the new email is Processed.

## Scenario 14: one possible case

Each example has Harry Stone as its only possible case. The case in `checkCaseId` must match `scenario-14-single-candidate-<expectedCase>-expected-case.json`, and Ruth Ellis must not change. `created` stands for the ID of a case the email creates.

| Example | AI-extracted child | Result | Case change | Rule path |
|---|---|---|---|---|
| `spec-r-new-id-low-name` | Name Harry; DfE D-71009 (a type Harry's case does not hold) | Folded to a new case (Harry Low 3), no possible matches | new case created; Harry's case does not change | 4, 5, 5c |
| `spec-r-single-high` | Name Harry Stone; DOB; address; GP; sibling; school Park Primary (High 21) | Folded to `spec-case-harry-stone` | email and school added | 4, 6c, 8b |

## Scenario 15: agreed matching rules

These examples cover the Coverage Review items Jamie answered on 27 November 2026 (A1 to A4, A7 to A10, B7, B12). Each example has its own small family of cases, and Zoe Quill must not change in any example. In the first outline, the case in `checkCaseId` must match `scenario-15-agreed-rules-<expectedCase>-expected-case.json`. The second outline checks the email only, because whether a Conflict adds a conflict to the case is still open (A5).

| Example | Review | AI-extracted child | Result | Case change | Rule path |
|---|---|---|---|---|---|
| `spec-t-new-id-name-dob` | A1 | Amber Lane; DOB; DfE D-81001 (a type Amber's case does not hold) | Folded to `spec-case-amber-lane` | email and DfE ID added | 4, 5, 5b |
| `spec-t-diff-nhs-name-only` | A8 | Bella Ford; NHS 131 313 9002 (Bella's case has 131 313 0002); no DOB | Folded to a new case, no possible matches (Bella Low 5) | new case created; Bella's case does not change | 4, 5c (through 6c and 8) |
| `spec-t-parent-and-medium` | A2 | "Cal"; DOB; parent Dana Cole | Conflict: Calvin Medium 10, Callie Low 7 | not checked | 4, 6, 6b |
| `spec-t-two-parent-matches` | A3 | "Dom"; parent Erin Dale | Conflict: Dominic Low 7, Dominique Low 7 | not checked | 4, 6, 6b |
| `spec-t-parent-dob-differs` | A4 | Ethan Moore; DOB a day out; parent Faye Moore | Conflict: Ethan Low 9 | not checked | 4, 6, 6a (clash) |
| `spec-t-high-and-medium` | A7 | Finn Hart; DOB; address; GP; sibling | Conflict: Finn High 21, second Finn Medium 12 | not checked | 4, 6c, 7, 7e |
| `spec-t-nhs-and-name-dob` | A9 | Gary Holt; DOB; NHS 131 313 0008 | Conflict: Gary High 22, second Gary Medium 12 | not checked | 4, 5, 5a |
| `spec-t-address-dob-differs` | A10 | Hugo Reed; DOB 2010-01-10 (case 2014-03-10); address | Conflict: Hugo Medium 10 | not checked | 4, 6c, 8b (clash) |
| `spec-t-unknown-id-no-name` | B7 | no name; NHS 131 313 9011; DOB | PendingMatch, no possible matches (Isla Low 7) | not checked | 4, 5c (through 6c and 8) |
| `spec-t-parent-needs` | B12 | Jack Lowe; parentNeeds "Needs an interpreter" | PendingMatch: Jack Low 7 (name 5, parentNeeds 2) | not checked | 4, 6c, 8a |

## Token reference

The `case-creation-*` files are templates. The other fixtures are plain JSON except where noted. Values come from the scenario's `the scenario values are` and `the child identifiers are` tables.

| Token | Form | Source |
|---|---|---|
| `{{emailId}}`, `{{conversationId}}`, `{{parentName}}`, `{{parentEmail}}` | text, inside quotes | scenario values |
| `{{childName:json}}`, `{{nhsNumber:json}}`, `{{dateOfBirth:json}}` | JSON literal, `null` when blank | child identifiers |
| `{{attributes}}` | JSON array with `confidenceBand`, for the AI-extract input | other identifiers |
| `{{expectedAttributes}}` | JSON array with `type` and `value` only, for the expected output | other identifiers |
| `{{childRelationships}}` | up to two `parent` relationships, or `[]` | `childParentName` / `childParentEmail`, `childParent2Name` / `childParent2Email` |
| `{{expectedRelationships}}` | same relationships as the API returns them (`confidenceBand: VeryLow`), or `[]` | same as above |
| `{{expectedMatches}}` | ordered `entityId:ConfidenceBand:score` list, or `[]` when blank | `expectedMatches` column |
| `{{expectedStatus}}` | `PendingMatch` by default | `expectedStatus` column |
| `{{expectedCaseId:json}}` | matched case ID, or `null` | `expectedCaseId` column |
| `{{graphMessageId}}`, `{{caseAlias}}`, `{{subject}}`, `{{childLabel}}`, `{{identifierLines}}` | derived | derived |

`expectedCaseId` takes the value `created` when the product should create a case. The step accepts any non-empty case ID in that case.

Attributes are compared on `type` and `value` only. An unknown token fails the run.

The step `the case "<caseId>" should have conflict "<expected>"` reads the case from the API and checks its `conflicts` list. The expected value is `Band: matchedOn` for exactly one conflict from this email, or blank for no conflicts. It checks the email ID, band and `matchedOn`, and that `flaggedAt` is present, not its value.

## Scores used by the fixtures

The Examples' `expectedMatches` scores were set by hand, not calculated by the production scorer. The fixture scores are:

- Name: exact full name 5, first name or fuzzy name 3, initials 3. Only the best name rule counts.
- Date of birth: 7.
- Each strong identifier: 10 (NHS, Synergy, DfE, Mosaic).
- The child's extracted parent: name 2, email 2.
- Attributes: address 5, GP 2, siblings 2, parentNeeds 2.

Resulting bands: Low below 10, Medium 10 to 19, High 20 and above.

## Adding a scenario

1. Copy the five role files (`data`, `queue`, `graph-email`, `ai-extract`, `expected-result`) for the next number.
2. Keep the shared IDs in step: `emailId`, `conversationId`, Graph message ID and `receivedDateTime`.
3. Add a section above and a row to the scenario summary.
4. For any new case, add a rule path to the example row, and check the rule exists in `MATCHING-RULES.md`.
