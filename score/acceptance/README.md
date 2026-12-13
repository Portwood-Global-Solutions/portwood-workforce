# Acceptance scenarios

One Gherkin file per module, `score/acceptance/<module>.feature` (the module prefix in lower case:
`asg.feature`, `hrs.feature`). Each scenario is one thing a person or another service does, written
as Given, When, Then. Test writers write them before any code (build rule 2). The test harness turns
them into Apex tests, Vitest tests, and the Playwright and API regression scripts under
`tests/regression/` (standing rule 13). The same words seed the how-to articles, so they are plain.

```bash
node tools/acceptance/check.ts                  # every module
node tools/acceptance/check.ts --modules asg,hrs  # only these modules
```

The check fails when a card's acceptance name has no scenario, when a scenario has no `@card:` tag,
when a tag names a card that does not exist, or when a scenario a card names is not tagged with that
card.

## How a file looks

```gherkin
@module:asg
Feature: Assignment
  Puts people on shifts and takes them off: staff assignment, self sign-up in the portal,
  group sign-up, cancellations, rosters, and each person's schedule.

  @card:ASG-001 @card:ASG-003 @api @ui @op:Assignment.assignPeople
  Scenario: A coordinator adds two people to a shift
    Given a Shift "Saturday Food Sort" with 10 People Needed and 8 Confirmed Assignments
      """
      Shift = PW_Shift__c (PW_Capacity__c = 10)
      Assignment = PW_Assignment__c (PW_Status__c = Confirmed)
      """
    And two eligible volunteers, "Ana Ruiz" and "Ben Cole"
    When the coordinator adds Ana and Ben to the shift with notify "Email"
    Then each of them has an Assignment on the shift with Status "Confirmed"
    And the shift shows 0 Open Spots
    And a "Shift confirmed" email is queued for each of them
    And one PW_Assignment_Changed__e event is published for each new Assignment
```

- Start the file with `@module:<module>` and `Feature: <service or area name>`, then one or two
  plain sentences about the module.
- No `Background`, `Rule`, or `Scenario Outline`. Every scenario stands on its own, so the harness
  can turn each into one test.
- Indent with two spaces. Scenario names are unique within a file.

## Tags

| Tag                         | Meaning                                                                                                           | When                                                                                                                               |
| --------------------------- | ----------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `@card:<ID>`                | A task card that names this scenario, for example `@card:ASG-003`                                                 | Always. One tag for every card that lists the scenario name; a bulk or extra scenario carries the card whose test plan asks for it |
| `@api`                      | Run against the service: the Apex service in a test, or the REST or Aura entry point in the API regression script | When the scenario calls a contract operation                                                                                       |
| `@ui`                       | Run through the screen in Playwright (and in Vitest or Jest on the mocks)                                         | When the card has a `regression.ui` path                                                                                           |
| `@op:<Service>.<operation>` | The contract operation the When step calls, exactly as in `score/contracts`                                       | One per operation the When calls; a UI scenario names the operations the screen calls                                              |
| `@guest`                    | The caller holds a portal session with the `self` scope (`guestToken`)                                            | Portal operations for a signed-in person                                                                                           |
| `@lead`                     | The caller holds a session with the `lead` scope (`leadToken`)                                                    | Shift lead tools                                                                                                                   |
| `@kiosk`                    | The caller is a registered kiosk (`kioskToken`)                                                                   | Kiosk operations                                                                                                                   |
| `@public`                   | No session at all (`public` callers)                                                                              | Published lists, the apply form, sign-in                                                                                           |
| `@system`                   | Another service, a job, a trigger, or a Flow calls it                                                             | `system` callers with no person in the loop                                                                                        |
| `@negative`                 | The call is refused or the answer is an error                                                                     | Error cases from the card's test plan                                                                                              |
| `@security`                 | Session, scope, sharing, or user-mode checks                                                                      | Missing, expired, revoked, or forged sessions; another person's Id; a user without the permission set group                              |
| `@bulk`                     | 200 records (or the operation's `maxItems`) in one call, inside the contract's budget                             | At least one per service card                                                                                                      |
| `@a11y`                     | Keyboard-only and axe checks                                                                                      | Screen, portal, and LWC cards                                                                                                      |
| `@rehearsal`                | Needs a packaged install beside another product (such as NPSP), so it runs in the nightly rehearsal orgs           | Scenarios that read or write another package's fields through describe-guarded queries                                            |

Tags go on one line above the scenario, in this order: cards, `@api`/`@ui`, `@op:`, caller,
then `@negative`, `@security`, `@bulk`, `@a11y`, `@rehearsal`.

## Writing the steps

**Given** sets up data the test data factory can build (`PW_TestDataFactory`, or the sample-data
plan in a regression org). Name objects and fields by their labels (Shift, People Needed,
Assignment, Status), and put the API names in a doc string under the step when they help the
harness (`score/model` has both). Give concrete values: names, counts, dates relative to today
("tomorrow at 9:00", "3 days ago"), and the person the caller is.

- People: `a volunteer "Ana Ruiz"`, `a coordinator`, `a shift lead "Lee Park"`, `a user with no
Portwood permission set`.
- Sessions: `Ana is signed in to the portal` (a live `PW_Portal_Session__c` with Mode Magic Link),
  `Lee is signed in with lead tools`, `the kiosk "Front Desk" is registered`. Bad sessions: `no
session`, `a blank session`, `an expired session`, `a revoked session`, `a forged session`, `a
session without the lead scope`.
- Settings: `Portwood Settings has Hours Approval Mode "Coordinator"` (`PW_Settings__mdt`, record
  `Default`).

**When** is one action, named in the words a person would use ("the coordinator approves the ten
entries"). The `@op:` tag says which operation it calls. For a portal call, the session goes in the
POST body.

**Then** says what anyone can check afterwards:

- Records and field values: `Then Ana has an Assignment on the shift with Status "Waitlisted" and
Waitlist Position 1`.
- The answer: `Then the answer lists 3 entries, the first-timer flagged with firstShift true`.
- Errors: `Then the call is refused with "PW_Error_Asg_Shift_Full"` (the label key from the
  contract). A portal call also says the HTTP status: `with status 401`. A screen says `the step
shows the message for "PW_Error_Asg_Shift_Full"`.
- Nothing changed: `And no Assignment is created`, `And no query runs` (session checks happen before
  any query).
- Email: `And a "Shift cancelled" email is queued for Ana` (through `Messaging.sendTemplated`, so the
  harness checks the queued message, not a real send).
- Events: `And a PW_Assignment_Changed__e event is published with Status "Cancelled"`.
- Budget: `And the call stays within 14 SOQL queries and 3 DML statements` (from the contract).

## Bulk scenarios

Every service card has at least one `@bulk` scenario with 200 records (or the operation's
`maxItems`, when it is smaller), saying which records the factory makes, the one call, and the
budget the call must stay inside.

## Security scenarios

Every portal, lead, and kiosk operation needs:

- a missing, blank, expired, revoked, or forged session answers 401 with `PW_Error_Not_Authorized`
  before any query runs, and
- an Id that belongs to someone else (another person's assignment, a shift the lead does not lead)
  answers `PW_Error_Not_Authorized` and changes nothing.

Staff operations need one user-mode scenario: a user with none of the contract's permission sets
sees no records and changes none.
