# Movement 1: the first slice

Status: **plan**. Movement 1 has not started. It starts only when the maintainer says go.

## Why a slice first

The preview org (`pwv-preview`) runs Movement 0: a Console with one demo wizard on fixed sample
answers. The task board orders Movement 1 by dependency waves. That order merges 42 wave 1 cards,
most of them services with no screen, before anyone can click a real task. So the first cards of
Movement 1 are re-sequenced into one thin flow that works end to end on real records. The flow has
no mock transport, no sample answers, and no fixed inputs, and each card deploys to the preview org
the day it merges.

The flow:

1. A coordinator creates an event in the Console.
2. They add roles and shifts. The wizards save real records.
3. A volunteer finds the shift in the portal and signs up, in small org mode with a magic link.
4. The volunteer gets the confirmation email.
5. Staff check the volunteer in on the day.
6. The hours are recorded.

The cards are marked in the score with `slice: first` and a `priority` (their merge round). The
validator checks the order, and the task board shows it (`docs/build/task-board.md`, "Slice:
first"). Both are described in `score/tasks/README.md`.

## The flow, step by step

| Step | Screen (route) | Operations it calls | Cards |
| --- | --- | --- | --- |
| 1. Create an event | New event wizard (`#/events/new`) | `EventRegistration.saveEventDraft`, `publishEvent`, `listEvents`; `ShiftGeneration.listPrograms`; `ProviderSlots.getSlotStatuses` | EVT-004 screen; EVT-001, SHF-001, PRV-001 services |
| 2a. Add roles | New program wizard (`#/programs/new`) | `ShiftGeneration.saveProgramDraft`, `publishProgram`, `listPrograms` | SHF-004 screen; SHF-001 service |
| 2b. Add shifts | Recurring schedule wizard (`#/schedules/new`) | `ShiftGeneration.previewPattern`, `publishPattern`, `listPrograms`; `Setup.saveWizardDraft` | SHF-005 screen; SHF-002, SHF-001, SET-003 services |
| 2c. Wizards save real records | Every Console wizard | `Setup.saveWizardDraft`, `listWizardDrafts`, `discardWizardDraft` | CON-001 (live transport), CON-002 (live adapters, **new**) |
| 3a. Open the portal and sign in | Portal shell, Sign in (`{{site}}/#/sign-in`) | `Setup.getPortalBranding`; `PortalIdentity.whoAmI`, `requestSignIn`, `exchangeLink`, `exchangeCode` | POR-001, IDN-004 pages; SET-002, IDN-001 services |
| 3b. Find a shift and sign up | Sign up for a shift (`{{site}}/#/shifts`) | `Matching.recommendShifts` (or `listOpenShifts`, amendment A3); `Assignment.claimShift`, `claimShiftForMembers`; `Eligibility.checkMyEligibility`; `Waitlist.getMyWaitlistPlace` | ASG-004 page; MAT-001, ASG-002, ELG-001, WTL-001 services |
| 4. Confirmation email | (email) | `Messaging.sendTemplated` with `PW_Shift_Confirmation`, sent by `claimShift` | MSG-001, ASG-002 |
| 5. Check in on the day | Today (`#/today`) | `ShiftGeneration.listCalendar`; `Assignment.listShiftRoster`; `Hours.applyRosterActions`, `addWalkIn`, `closeOutShift` | HRS-004 screen; SHF-003, ASG-001, HRS-001 services |
| 6. Hours recorded | Today, close-out summary | `Hours.closeOutShift` writes Hours and Hours Status on the Assignment | HRS-001 (decision D4) |

Supporting cards pulled in because a slice service calls them: MSG-001 (every email), WTL-001
(claim, cancel, and check-out promote from the waitlist), ELG-001 (claim checks eligibility).

## What "real" means here

- **In the org, screens call live services.** CON-001 puts the Console on the Apex REST transport
  (decision 0002) and keeps the mock transport for Vitest and local dev. CON-002 replaces the
  Movement 0 memory drafts and the sample "Grant number" field with live drafts. The portal uses
  its generated fetch transport on the `PW_Volunteer_Portal` site (decision 0001).
- **A slice card merges only after the cards that build what it calls.** Its builder starts earlier,
  on the generated mocks (screens) or the generated stubs and test doubles (services), as build rule
  1 says. The merge waits, so the preview org never shows a "not built yet" (501) answer. The
  validator checks this for slice cards. The board lists it as "Merges after": the `depends_on`
  cards plus the cards that implement each consumed operation.
- **Real records.** The maintainer creates the program, event, shifts, and sign-up in the preview org
  by clicking. Sample data is never needed to walk the flow (see the deploy rule below).

## Before the first card starts

These are not Movement 1 cards. They close Gate 0 or need a decision.

| # | What | Owner | Blocks |
| --- | --- | --- | --- |
| G0 | The maintainer's go to start Movement 1 | maintainer | everything |
| G1 | **Portal site and app scaffold.** Main has only the portal's generated parts (`api/generated`, `api/mocks`, `i18n/generated`, the guest resources, the permission sets). The Experience site (Network, CustomSite, DigitalExperience bundle and config for `PW_Volunteer_Portal`, URL prefix `volunteer`), `PW_Portal.uibundle-meta.xml`, `index.html`, `package.json`, `vite.config.ts`, `ui-bundle.json`, the app entry, the test harness, and the portal's `src/ui`, `src/wizard`, and i18n runtime exist only on `m0/spike`, and no card owns them. The tokens generator already skips the portal styles because "its UI bundle is not in the repository yet". Port them to main without the spike-only objects and classes. Recommended as Gate 0 close-out by the integrator and the platform track, about 2 to 3 hours. If the conductor prefers cards: POR-002 (site, admin article "Turn on the volunteer portal") and POR-003 (app scaffold and kit wiring), with POR-001 depending on POR-003. | integrator, platform | POR-001, then IDN-004 and ASG-004 |
| G2 | **Contract amendment A1** (required): the schedule wizard has no way to list a program's roles (below). Plus A2 and A3 if approved. | architect, conductor | SHF-001, SHF-005 (and ASG-004 with A3) |
| G3 | Decisions D1 to D9 (below) | maintainer, conductor | as listed |

### Contract gaps

- **A1 (required). No staff operation lists a program's roles.** `ShiftPatternDraft.roleId` and
  `ShiftDraft.roleId` need a role, but `ProgramView` has only `roleCount`, and no `listRoles`
  exists. Add `roles: List<RoleSummary>` to `ProgramView`, with `RoleSummary { roleId: Id, name:
  String }`, filled by `listPrograms` (SHF-001, within its 3 SOQL budget). SHF-005 then offers the
  roles of the chosen program. No card change is needed beyond SHF-001's tests.
- **A2 (recommended). Shifts from the schedule wizard cannot belong to the event.**
  `ShiftPatternDraft` has no `eventId`; only `createShift` (SHF-003, used by the calendar screen
  SHF-006) has one. Add `eventId: Id?` to `ShiftPatternDraft`, saved on each generated shift
  (SHF-002). SHF-005 gets an optional "Which event?" step, consumes `EventRegistration.listEvents`,
  and moves to priority 3 (it then merges after EVT-001). Without A2, steps 1 and 2 still work, but
  the shifts are not tied to the event.
- **A3 (recommended). No public "published shifts" read exists.** CLAUDE.md and the contracts README
  name published opportunities as a public read, but the only shift list the portal can call is
  `Matching.recommendShifts`, which is signed-in and returns the volunteer's top N by score. In an
  org with sample data, a new shift may not be in the top N. Add a public
  `ShiftGeneration.listOpenShifts` (callers `public`, exposure `rest`; filters for dates, program,
  and chapter; output a list of shift, role, program, place, times, and spots left) in a new
  Opportunities part, built by a new service card **SHF-007** at priority 1. ASG-004 consumes it in
  place of `recommendShifts`, and a later "shifts for you" page (MAT-004 or a new card) takes
  `recommendShifts`. MAT-001 then leaves the slice, so the count stays at 24 with a smaller card in
  place of a five-operation one.
- **A4 (optional).** `publishEvent` refuses an event with no ticket type
  (`PW_Error_Evt_No_Tickets`), even a volunteer-only event. The slice uses one free ticket type
  (D5). A4 would exempt Volunteer events.

### Decisions

| # | Question | Recommendation |
| --- | --- | --- |
| D1 | The portal's UI kit, wizard engine, and i18n runtime (part of G1): many portal cards read `PW_Portal/src/ui/` and `src/wizard/`, which do not exist. | Point the portal at the Console's kit through a Vite and TypeScript alias, so one kit serves both and CPD finds no copy. The design track first checks that the kit has no Console-only imports. A shared folder or a separate portal kit are the alternatives. |
| D2 | Take amendment A2 (shifts tied to the event)? | Yes |
| D3 | Take amendment A3 (public open shifts, SHF-007)? | Yes |
| D4 | Step 6 says "time entry". In the model, hours for a shift are recorded on the Assignment at check-out (`PW_Hours__c`, `PW_Hours_Status__c`) and shown as an hours line with source Shift. `PW_Time_Entry__c` is for hours not tied to a shift. | Accept Assignment hours for the slice. Logging off-shift hours is HRS-002 (first after the slice). |
| D5 | Events need a ticket type to publish. | The demo event gets one free ticket type, "General". A4 is optional. |
| D6 | The live merge rule. The validator enforces it for slice cards. | Apply it to every Movement 1 screen, portal page, and LWC: after CON-001 merges, a screen merged before its services shows "not built yet" in the preview org. |
| D7 | The demo volunteer and email in the preview org. | The maintainer makes his own Contact, with an inbox he reads, by hand. It is not a sample record, so a sample data reset never deletes it. Email deliverability is set to All email. Portwood quiet hours and the daily limit must not hold the confirmation. The demo shift is on the day he will check in (check-in works only on the shift's day). These are org setting changes the maintainer makes or approves. |
| D8 | RT-06, the large org mode login (decision 0001, follow-up F1). Its two `[RT-06]` security scripts are tagged `@card:POR-001`, and `generate:check` fails if POR-001 is marked done while they are still todo. But POR-001 owns no Apex, and no contract operation describes that login resource. | The architect adds the operation and a service card (proposed IDN-006, after the slice), and the red team moves the two scripts to it. Until then POR-001 can merge but not be marked done. This does not block the small org mode demo. |
| D9 | How many `ci:local` runs at once on the maintainer's Mac, within the Dev Hub's daily scratch org limit (about 30 runs for the slice, with retries). | Three at once. Or two at once, with 2 or 3 ready cards checked together in one `ci:local --full` run (build rule 9). This is the biggest lever on the estimate. |

## The slice in merge order

24 cards. **New**: CON-002. **Changed**: CON-001, EVT-004, EVT-006, HRS-004 (below). The rest are
unchanged apart from `slice` and `priority`. The slice takes 12 cards from wave 1, 10 from wave 2,
and 2 from wave 3.

`priority` is the merge round. A card's "Merges after" cards are all in an earlier round, and it can
merge as soon as they have merged. It does not wait for the whole earlier round.

| Priority | Card | Title | Section | Starts after | Merges after |
| ---: | --- | --- | --- | --- | --- |
| 1 | CON-001 | Find your way around the Console (**changed**) | screen | - | - |
| 1 | ELG-001 | Eligibility service: checks | service | - | - |
| 1 | MSG-001 | Messaging service: sends | service | - | - |
| 1 | PRV-001 | Provider slots service: slots | service | - | - |
| 1 | SET-002 | Setup service: settings | service | - | - |
| 1 | SET-003 | Setup service: drafts | service | - | - |
| 1 | SHF-001 | Shift generation service: programs | service | A1 | - |
| 1 | SHF-002 | Shift generation service: patterns | service | (A2) | - |
| 2 | CON-002 | Pick up a wizard where you stopped (**new**) | screen | CON-001 | CON-001, SET-003 |
| 2 | EVT-001 | Event registration service: setup | service | - | PRV-001 |
| 2 | IDN-001 | Portal identity service: sign in | service | - | MSG-001 |
| 2 | MAT-001 | Matching service: ranking (leaves with A3) | service | ELG-001, MSG-001 | ELG-001, MSG-001 |
| 2 | SHF-004 | Start a new program | screen | CON-001 | CON-001, SHF-001 |
| 2 | SHF-005 | Plan a recurring schedule (priority 3 with A2) | screen | CON-001, A1 | CON-001, SET-003, SHF-001, SHF-002 |
| 2 | WTL-001 | Waitlist service | service | ELG-001, MSG-001 | ELG-001, MSG-001 |
| 3 | ASG-001 | Assignment service: staff | service | ELG-001, MSG-001 | ELG-001, MSG-001, WTL-001 |
| 3 | ASG-002 | Assignment service: portal | service | ELG-001, MSG-001, WTL-001 | ELG-001, MSG-001, WTL-001 |
| 3 | EVT-004 | Create an event (**changed**) | screen | CON-001 | CON-001, EVT-001, PRV-001, SHF-001 |
| 3 | HRS-001 | Hours service: roster | service | WTL-001 | MSG-001, WTL-001 |
| 3 | POR-001 | Get around the volunteer portal | portal | G1 | IDN-001, SET-002 |
| 3 | SHF-003 | Shift generation service: calendar | service | - | MSG-001, WTL-001 |
| 4 | ASG-004 | Sign up for a shift | portal | POR-001 | ASG-002, ELG-001, MAT-001, POR-001, WTL-001 |
| 4 | HRS-004 | Check people in on the day (**changed**) | screen | CON-001 | ASG-001, CON-001, HRS-001, SHF-003 |
| 4 | IDN-004 | Sign in to the volunteer portal | portal | POR-001 | IDN-001, POR-001 |

(A1, A2, and G1 in "Starts after" are the gates above. They are not card dependencies, so the
generated board does not show them.)

Within a round, start the cards on the critical path first: MSG-001 and ELG-001, then WTL-001, then
ASG-002 and HRS-001. SHF-004, SHF-005, and EVT-004 come next so the Console half of the flow shows
early.

## What runs in parallel

- **One owner per file.** The validator rejects two cards that own the same path, and the 24 slice
  cards own disjoint files. Each screen owns its own folder, labels file, screen file, and article.
  Permission sets, labels, and navigation are assembled from per-module fragments. CON-001 and
  CON-002 split the Console shell: CON-001 owns routes, layout, navigation, the API provider, Home,
  the not-found page, and the URL helpers; CON-002 owns `src/console/services.ts` and the new draft
  adapter.
- **Builders.** Every card follows the usual cycle: a test writer writes the tests and regression
  scripts from the card, a different builder writes the code, a reviewer approves (and the red team
  for portal cards), and the card is checked with `ci:local`, merged, and deployed. Screens and
  pages build on mocks as soon as their `depends_on` cards have merged. Services build against the
  generated interfaces and stubs.
- **A lane plan for five builders** (nominal pace, from the simulation below; times are hours from
  the start):

| Lane | Cards in order (start time) |
| --- | --- |
| 1 | MSG-001 (0), CON-001 (1.25), WTL-001 (2.5), CON-002 (3.75), ASG-002 (5.0) |
| 2 | ELG-001 (0), POR-001 (1.25), SHF-001 (2.5), EVT-004 (3.75), HRS-001 (5.0) |
| 3 | SET-002 (0), SET-003 (1.25), SHF-002 (2.5), SHF-004 (3.75), ASG-004 (5.0) |
| 4 | PRV-001 (0), EVT-001 (1.25), ASG-001 (2.5), SHF-005 (3.75), HRS-004 (5.0) |
| 5 | IDN-001 (0), SHF-003 (1.25), MAT-001 (2.5), IDN-004 (3.75) |

## The critical path

Two chains have the same length. At the nominal pace (1.25 hours to test, build, and review, then
0.75 hours to check with `ci:local`, merge, and deploy):

- **Services**: MSG-001 or ELG-001 (2.0 h) → WTL-001 (2.0 h, at 4.0 h) → ASG-002 and HRS-001 (2.0 h,
  at 6.0 h) → the merges of ASG-004 and HRS-004, already built on mocks (0.75 h) = **6.75 h**.
- **Portal**: G1 done → POR-001, built in parallel, merges after IDN-001 (MSG-001 2.0 h → IDN-001
  2.0 h → POR-001 merge 0.75 h, at 4.75 h) → ASG-004 build (1.25 h, at 6.0 h) → ASG-004 merge after
  ASG-002 (0.75 h) = **6.75 h**.

WTL-001 sits on the services chain because claim, cancel, and check-out promote from the waitlist.
IDN-001 sits on the portal chain because sign-in sends its link by email. MSG-001 is under both.

## Estimate

**About 10 hours of agent time from the first card to the maintainer clicking the whole flow in the
preview org**, if G1 and A1 are done before the start and `ci:local` runs three at a time. That is
about one working day. The range is 6 to 16 hours.

Inputs, from Movement 0's observed pace: Movement 0 took about a day of agent time; a card cycle is 1
to 3 hours (nominal 2: 1.25 hours to test, build, and review, then 0.75 hours to check with
`ci:local`, merge, and deploy); 4 to 6 builders run in parallel. The slice has 24 cards.

1. **Build throughput**: 24 cards × 1.25 h = 30 builder-hours. Spread over 5 builders, that is 6.0 h.
2. **Merge throughput**: 24 × 0.75 h = 18 `ci:local`-hours. At three at once that is 6.0 h; at two at
   once, 9.0 h. Every merge runs on the maintainer's Mac, so this is the real bottleneck.
3. **Critical path**: 6.75 h (above).
4. The lower bound is the largest of these: 6.75 h. Scheduling the real dependency graph (each card
   starts when its `depends_on` cards have merged and merges after its "Merges after" cards; A1 lands
   1.5 h in) gives **8.25 h** with 5 builders and three `ci:local` runs at once:

| Pace | Builders | `ci:local` at once | All merged |
| --- | ---: | ---: | ---: |
| nominal (2 h cycle) | 4 | 3 | 9.0 h |
| nominal | 5 | 3 | 8.25 h |
| nominal | 6 | 3 | 7.5 h |
| nominal | 4 to 6 | 2 | 10.25 h |
| fast (1 h cycle) | 4 to 6 | 3 | 4.5 h |
| slow (3 h cycle) | 5 | 3 | 12.75 h |
| slow | 6 | 3 | 11.25 h |

5. **Retries**: about 1 card in 5 needs a second `ci:local` run (the budget allows three). That is 5 ×
   0.75 h = 3.75 `ci:local`-hours, or about 1 h at three at once.
6. **Final click-through** in the preview org, and fixes for what it finds: about 1 h.
7. **Total (nominal)**: 8.25 + 1 + 1 ≈ **10 h**. At two `ci:local` runs at once, about 12.5 h. Fast:
   about 6 h. Slow: about 15 to 16 h.

As a sanity check, Movement 0 took about a day for a similar number of tracks.

Milestones at the nominal pace (5 builders, three `ci:local` at once), before retries:

| Hours | What the maintainer can click in the preview org |
| ---: | --- |
| about 3.25 | The Console runs on live services (CON-001); the demo is off Home and the menu |
| about 6 to 6.75 | Steps 1 and 2: new program with roles, new event, recurring schedule, and drafts in the org (SHF-004, EVT-004, SHF-005, CON-002) |
| about 6.75 to 7.75 | Steps 3 and 4: portal sign-in by magic link, sign-up, confirmation email (IDN-004, ASG-004) |
| about 8.25 | Steps 5 and 6: check-in and hours (HRS-004) |

What moves the estimate:

- G1 or A1 late. Each overlaps for free up to about 2.5 h into the slice. After that the portal chain
  or the SHF cards slip hour for hour.
- `ci:local` capacity, and whether runs need the maintainer at the keyboard. The estimate assumes
  they run unattended on his Mac and that the Dev Hub's daily scratch org limit allows about 30 runs.
- A3 changes little: about 0.25 to 0.5 h saved.
- Card splits (below) save about 0.5 h, because merge capacity, not card size, bounds the slice.

## Deploying to the preview org the same day

**Rule: every slice card deploys to `pwv-preview` the same day it merges, and the demo data keeps
working.** After each merge, the integrator:

1. Pulls main, runs `npm run generate:check`, and builds `PW_Console` (and `PW_Portal` once G1 is
   in).
2. Deploys `force-app/core`, then `force-app/portal`, to `pwv-preview` with `sf project deploy
   start --test-level NoTestRun`. The tests already passed in the card's fresh `ci:local` org.
   After G1, the first portal deploy also publishes the site.
3. Never runs the regression runner against `pwv-preview`. With `--org`, it reloads sample data with
   `--reset`, which deletes what the sample data tool made, and the scripts create test records.
4. Reloads sample data only with the maintainer's OK.
5. Keeps the maintainer's demo records safe: his program, event, shifts, and Contact are made by
   hand, not by the sample data tool, so a reset never deletes them (D7).
6. Requires any card that renames, removes, or changes a picklist to bring its own data fix for
   records already in the preview org.
7. Smoke-checks without writing data: opens Console Home, the new card's screen, and (after
   POR-001) the portal home page, and confirms no 501 "not built yet" answers.
8. Sends the maintainer one line: what is new and the link to try it.
9. Watches the preview org's expiry date and raises it a week ahead.

If a deploy fails, the line stops for the preview org only. The next merge waits until the deploy is
fixed or the card is reverted (build rule 10).

## The maintainer's click path (when the slice is done)

Before starting: D7 is done (his own Contact, deliverability on, the shift on the day of the demo).

1. Open the Console: `{{org}}/app/c__PW_Console#/`. Home shows the tasks and any drafts.
2. **Start a new program** (`#/programs/new`): name it, add one role (for example "Packer"), and
   publish it.
3. **Create an event** (`#/events/new`): pick the program, set today's date and place, and add one
   free ticket type "General". Publish it.
4. **Plan a recurring schedule** (`#/schedules/new`): pick the program and the role (A1), the event
   (A2), today's weekday, a start of today, one week, and 2 people. Press Stop once to see the draft
   saved on Home, open it again, and publish. Today's shift is created.
5. Open the portal sign-in page: `{{site}}/#/sign-in`. Enter his email. The sign-in email arrives;
   its link signs him in.
6. **Sign up for a shift** (`{{site}}/#/shifts`): find today's shift and sign up. The confirmation
   email arrives.
7. Back in the Console, **Today** (`#/today`): pick today's shift, click Check in next to his name,
   then Close out shift.
8. The close-out summary shows the hours recorded. The Assignment record shows Hours and Hours
   Status.

## Card changes on this branch

- **Tooling**: optional card fields `slice` and `priority`
  (`tools/generators/contracts/lib/tasks.ts`); a validator rule that checks the merge order of a
  slice (`cardRules.ts`); and a "Slice" table on the task board (`board.ts`). Documented in
  `score/tasks/README.md`.
- **All 24 slice cards**: `slice: first` and `priority`.
- **CON-001 (changed)**:
  - The provider uses the Apex REST transport in the org and the mock transport in Vitest and dev.
  - It exports the one function that builds the client.
  - It owns Home, the not-found page, the URL helpers, and the shell test.
  - Home lists the menu's tasks and the drafts. The demo leaves Home and the menu but keeps its route,
    with its sample field, for the CON-000 script.
  - It drops `Insights.getHomeTodos`: INS-001 builds it in wave 4, and INS-004 (the Home screen)
    already consumes it with equivalent scenarios. Its three Home to-do scenarios are removed from
    `con.feature`.
  - It has two new scenarios: live services in the org, and Home with tasks and drafts.
- **CON-002 (new)**: "Pick up a wizard where you stopped". It owns `src/console/services.ts` and a
  draft adapter on the Setup draft operations, removes the sample field outside the demo, and has
  three scenarios, a coordinator article, and regression scripts.
- **EVT-004 (changed)**: consumes `ShiftGeneration.listPrograms` (the wizard needs a program) and
  has a new scenario for it. Its scenario "The event shows on the portal after publishing" moves to
  EVT-006, the card that shows it. Otherwise EVT-004 could not pass until EVT-003 and EVT-006
  merged.
- **HRS-004 (changed)**: consumes `ShiftGeneration.listCalendar`, so staff can pick today's shift,
  and its first scenario is tagged with it.
- The regression skeletons for CON-001, CON-002, EVT-004, EVT-006, and HRS-004 were regenerated
  (none had been started).

## Proposed, not made

These need an architect or a contract change, so they are not on this branch.

- **A1 to A4**, above, with their card edits.
- **Splits for speed** (each needs a contract `parts` change, which regenerates Apex):
  - MSG-001 (7 operations) → MSG-001 templated sends + MSG-007 bulk sends.
  - HRS-001 (7) → HRS-001 staff roster + HRS-013 lead and self check-in.
  - ASG-002 (5) → ASG-002 claim and schedule + ASG-010 group claim and led roster. ASG-004 would
    then split into ASG-004 (sign up yourself) + ASG-011 (sign up your group).

  Not recommended now: they save about 0.5 h. Split a card only if its first attempt goes over 400
  lines (build rule 12).
- **IDN-006** for RT-06 (D8).
- **Required custom fields**: no contract describes an org's required fields on Portwood objects,
  so CON-002's custom-fields adapter asks for none. A required custom field on Shift would make a
  publish fail with a plain validation message on the step. A Setup operation to describe them is a
  follow-up.
- **`depends_on` tidy-up**: IDN-001 calls `sendTemplated` without depending on MSG-001; SHF-003
  calls Waitlist and Messaging without depending on them; EVT-001 calls `getSlotStatuses` without
  depending on PRV-001; ASG-001 calls `promoteNext` without depending on WTL-001. Builders use the
  stubs, and the merge rule covers the slice, so this can wait.

## After the slice: the rest of wave 1

Wave 1 has 42 cards; 12 are in the slice. The other 30, in this order:

1. **Extend the slice's flow** (the maintainer's next clicks): HRS-002 hours entry (7 cards wait on
   it), HRS-003 hours approval, MSG-003 preferences, ELG-002 compliance, EVT-002 the event door.
2. **Services many wave 2 cards wait on**: GRP-001, MAT-002, PRV-002, REC-002, CHP-005 then CHP-001,
   GRP-003, IMP-001, INS-002, INS-003, INT-001, KSK-001, KSK-003, MSG-002, PRV-004.
3. **The rest**: MIG-001, MIG-002, PRV-003, RET-002, DRQ-002.
4. **Reports**, once their data exists: EVT-007, HRS-012, IMP-005, RET-005, WVR-006.

At the same pace that is about 30 × 0.75 h / 3 ≈ 7.5 to 9 hours more, roughly another day. Then
waves 2 to 4 follow, under the D6 merge rule.

## Risks

- **G1 is bigger than a port.** The spike's site may need cleanup to pass Code Analyzer at zero and
  the guest security suite. If so, card it (POR-002, POR-003) and start it first.
- **The portal kit (D1).** If the Console kit imports Console-only pieces, the alias fails and the
  design track must make the kit host-neutral first.
- **Email in the preview org.** Scratch org email deliverability and the Portwood daily limit can
  hold the confirmation and sign-in emails silently. Check D7 before the demo.
- **Large cards.** MSG-001, HRS-001, SHF-003, and MAT-001 each implement 5 to 7 operations. A
  retry costs about an hour on the critical path; split by contract part if one fails twice.
- **One Mac.** Every merge needs a `ci:local` run on the maintainer's Mac. If it is offline or busy,
  the slice waits.
