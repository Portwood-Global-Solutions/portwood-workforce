# Movement 1: the first slice and the fast lane

Status: **running**. The maintainer approved Movement 1 on Dec 13 and widened a **fast lane** (below)
to all of Movement 1, until the app works end to end. Then the full rules come back (card `CON-004`).

## Why a slice first

The preview org (`pwv-preview`) runs Movement 0: a Console with one demo wizard on fixed sample
answers. The task board orders Movement 1 by dependency waves. That order merges 44 wave 1 cards,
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
| 2b. Add shifts | Recurring schedule wizard (`#/schedules/new`) | `ShiftGeneration.listPrograms` (with each program's roles, A1), `previewPattern`, `publishPattern` (with the event, A2); `EventRegistration.listEvents`; `Setup.saveWizardDraft` | SHF-005 screen; SHF-001, SHF-002, EVT-001, SET-003 services |
| 2c. Wizards save real records | Every Console wizard | `Setup.saveWizardDraft`, `listWizardDrafts`, `discardWizardDraft` | CON-001 (live transport), CON-002 (live drafts) |
| 3a. Open the portal and sign in | Portal shell, Sign in (`{{site}}/#/sign-in`) | `Setup.getPortalBranding`; `PortalIdentity.whoAmI`, `requestSignIn`, `exchangeLink`, `exchangeCode` | POR-002 site and scaffold; POR-001, IDN-004 pages; SET-002, IDN-001 services |
| 3b. Find a shift and sign up | Sign up for a shift (`{{site}}/#/shifts`) | `ShiftGeneration.listOpenShifts` (public, A3); `Assignment.claimShift`, `claimShiftForMembers`; `Eligibility.checkMyEligibility`; `Waitlist.getMyWaitlistPlace` | ASG-004 page; SHF-007, ASG-002, ELG-001, WTL-001 services |
| 4. Confirmation email | (email) | `Messaging.sendTemplated` with `PW_Shift_Confirmation`, sent by `claimShift` | MSG-001, ASG-002 |
| 5. Check in on the day | Today (`#/today`) | `ShiftGeneration.listCalendar`; `Assignment.listShiftRoster`; `Hours.applyRosterActions`, `addWalkIn`, `closeOutShift` | HRS-004 screen; SHF-003, ASG-001, HRS-001 services |
| 6. Hours recorded | Today, close-out summary | `Hours.closeOutShift` writes Hours and Hours Status on the Assignment | HRS-001 (decision D4) |

Supporting cards pulled in because a slice service calls them: MSG-001 (every email), WTL-001
(claim, cancel, and check-out promote from the waitlist), ELG-001 (claim checks eligibility).

## What "real" means here

- **In the org, screens call live services.** CON-001 puts the Console on the Apex REST transport
  (decision 0002) and keeps the mock transport for Vitest and local dev. CON-002 replaces the
  Movement 0 memory drafts with live drafts. The portal uses its generated fetch transport on the
  `PW_Volunteer_Portal` site (decision 0001), which POR-002 brings over from the spike.
- **A card merges only after the cards that build what it calls** (D6). Its builder starts earlier,
  on the generated mocks (screens) or the generated stubs and test doubles (services), as build rule
  1 says. The merge waits, so the preview org never shows a "not built yet" (501) answer. The
  validator checks this for slice cards, and the board lists it as "Merges after": the `depends_on`
  cards plus the cards that implement each consumed operation. After the slice the conductor applies
  the same rule to every card (see "After the slice").
- **Real records.** The maintainer creates the program, event, shifts, and sign-up in the preview org
  by clicking. Sample data is never needed to walk the flow (see the deploy rule below).

## The fast lane

The maintainer approved it for all of Movement 1, until every golden journey is clickable in the
preview org. `docs/build/org-checks.md` has the commands.

**Per card, before it asks to merge**: `npm run ci:local -- --fast --org pwv-preview --card <ID>`.
That is the quick static checks, Vitest of a touched UI bundle, the Code Analyzer scan at zero, and,
holding the preview org's deploy lock, a deploy of only the changed metadata, the card's own Apex test
classes, and the guest security suite when guest-facing code changed. No fresh scratch org per card,
no coverage gate, no regression scripts.

**Per merge round**: the round's cards merge onto one integration branch, and
`npm run ci:local -- --full` runs once on it in a fresh scratch org: every static check, the scan at
zero, every Apex test with the coverage gate, the guest security suite, and the whole regression
suite. A failing round is bisected to the card, which is dropped and sent back; the rest merge. Then
the preview org is synced with main (`--fast --deploy-all`, under the lock). `--full` also runs before
any gate.

**Deferred, not dropped.** The fast lane puts off, for every card: tests written apart from the code
by a separate test writer (build rule 2), the regression scripts (standing rule 13), the how-to
article (standing rule 12), the red team pass for guest and public paths, and the full suite on every
merge. So nothing is lost, each module has one **catch-up card** (`section: catchup`) that covers
every card of the module that is not done and names what each one owes, one line per card. The
validator fails if a card that is not done is covered by no catch-up card, or by two.

| Catch-up card | Covers | Catch-up card | Covers | Catch-up card | Covers |
| --- | ---: | --- | ---: | --- | ---: |
| ASG-010 | 9 | IMP-006 | 5 | PRV-010 | 9 |
| CHP-006 | 5 | INC-007 | 6 | REC-005 | 4 |
| CON-003 | 2 | INS-007 | 6 | RET-006 | 5 |
| DRQ-005 | 4 | INT-007 | 6 | SCR-007 | 6 |
| ELG-004 | 3 | KSK-007 | 6 | SET-006 | 5 |
| EVT-008 | 7 | MAT-006 | 5 | SHF-008 | 7 |
| GRP-010 | 9 | MIG-005 | 4 | SWP-005 | 4 |
| HRS-013 | 12 | MSG-008 | 7 | TRN-006 | 5 |
| IDN-007 | 6 | PLC-005 | 4 | WTL-004 | 3 |
| | | POR-003 | 2 | WVR-007 | 6 |

**Restoring the full rules**: `CON-004`, "Restore the full rules", depends on all 29 catch-up cards.
It makes `--full` the default of `npm run ci:local` for every merge, keeps `--fast` for local
iteration only, and updates `docs/build/org-checks.md`, the pull request template, and this page.

The catch-up work is roughly 162 cards × 0.75 h ≈ 120 builder-hours: about 15 hours with 8
builders, 8 with 16, plus one `--full` run per round.

## Gates, amendments, and decisions

| # | What | State |
| --- | --- | --- |
| G0 | The maintainer's go | **Given** (Dec 13), with the fast lane |
| G1 | Portal site and app scaffold | **Now card POR-002**, priority 1 in the slice. POR-001 depends on it. Not a Gate 0 close-out. |
| A1 | `ProgramView.roles` (`RoleSummary`: roleId, name, visibility), filled by `listPrograms` | **In the contract** (SHF-001 builds it; SHF-005 offers the chosen program's roles) |
| A2 | `ShiftPatternDraft.eventId`, saved as the new Shift Pattern field Event (`PW_Event__c`) and copied to every shift | **In the contract and model** (SHF-002 builds it; SHF-005 gets an optional "Which event" step and moves to priority 3) |
| A3 | Public `ShiftGeneration.listOpenShifts` in a new Openings part | **In the contract**, built by new card **SHF-007** (priority 1). ASG-004 lists open shifts through it. MAT-001 leaves the slice; `Matching.recommendShifts` stays with CHP-003 and a later "shifts for you" page. |
| A4 | `publishEvent` refuses an event with no ticket type | Not taken; the demo event gets one free ticket type (D5) |

| # | Decision |
| --- | --- |
| D1 | **The portal uses the Console's kit through an alias.** POR-002's `vite.config.ts` and `tsconfig.json` point `@/ui`, `@/wizard`, and the i18n runtime at `PW_Console/src`; the portal has no copy. If the kit imports anything Console-only, the design track makes it host-neutral first. |
| D4 | **Hours for a shift are recorded on the Assignment at check-out** (`PW_Hours__c`, `PW_Hours_Status__c`). Off-shift hours are HRS-002, after the slice. |
| D5 | **The demo event has one free ticket type**, "General". |
| D6 | **Merge after services, for every Movement 1 screen, portal page, and LWC.** A screen merges after the cards that build the operations it calls. |
| D7 | **The demo volunteer is a test contact**, made by hand in the preview org (steps below). Not a person's real details. |
| D8 | **IDN-006** builds the large org mode login (RT-06, rules F1) as `PortalIdentity.loginLargeOrg` on the hand-built `PW_GuestLoginResource`. The red team retags the two RT-06 scripts from POR-001 to IDN-006 later; until then POR-001 can merge but not be marked done. |
| D9 | **Three `ci:local` runs at once** on the maintainer's Mac. In the fast lane only the round's `--full` run and a bisect use them; the shared resource per card is the preview org's deploy lock. |

### D7: the test contact in the preview org

The conductor does these in `pwv-preview` before the click-through. Use a test contact and a test
inbox the team reads, never a person's own name, address, or phone.

1. **Email**: Setup > Email > Deliverability: set Access level to **All email**.
2. **Portwood Settings** (Setup > Custom Metadata Types > Portwood Settings > Default): Sign-In Mode
   **Small**; Portal Address set to the site's address (`{{site}}/`); Quiet Hours Start and End such
   that the demo time is outside them; Sign-In Emails per Day above 0. Sender Address blank, or a
   verified organization-wide address.
3. **The contact**: create a Contact by hand (not through the sample data tool, so a sample data
   reset never deletes it), for example "Pat Tester", with the test inbox as Email, Volunteer Status
   Active, and email opt-in checked.
4. **The site**: once POR-002 is deployed, activate the site as its article "Turn on the volunteer
   portal" says.
5. **The shift**: when making the schedule in the click path, put a shift on the day of the demo.
   Check-in works only on the shift's day.

## The slice in merge order

25 cards. **New**: CON-002, SHF-007, POR-002. **Changed**: CON-001, EVT-004, EVT-006, HRS-004,
SHF-001, SHF-002, SHF-005, ASG-004, POR-001, MSG-001 (below). The rest are unchanged apart from
`slice` and `priority`. The slice takes 13 cards from wave 1, 8 from wave 2, and 4 from wave 3.

`priority` is the merge round. A card's "Merges after" cards are all in an earlier round, and it can
merge as soon as they have merged. It does not wait for the whole earlier round.

| Priority | Card | Title | Section | Starts after | Merges after |
| ---: | --- | --- | --- | --- | --- |
| 1 | CON-001 | Find your way around the Console | screen | - | - |
| 1 | ELG-001 | Eligibility service: checks | service | - | - |
| 1 | MSG-001 | Messaging service: sends | service | - | - |
| 1 | POR-002 | Turn on the volunteer portal (**new**) | portal | - | - |
| 1 | PRV-001 | Provider slots service: slots | service | - | - |
| 1 | SET-002 | Setup service: settings | service | - | - |
| 1 | SET-003 | Setup service: drafts | service | - | - |
| 1 | SHF-001 | Shift generation service: programs | service | - | - |
| 1 | SHF-002 | Shift generation service: patterns | service | - | - |
| 1 | SHF-007 | Shift generation service: open shifts (**new**) | service | - | - |
| 2 | CON-002 | Pick up a wizard where you stopped (**new**) | screen | CON-001 | CON-001, SET-003 |
| 2 | EVT-001 | Event registration service: setup | service | - | PRV-001 |
| 2 | IDN-001 | Portal identity service: sign in | service | - | MSG-001 |
| 2 | SHF-004 | Start a new program | screen | CON-001 | CON-001, SHF-001 |
| 2 | WTL-001 | Waitlist service | service | ELG-001, MSG-001 | ELG-001, MSG-001 |
| 3 | ASG-001 | Assignment service: staff | service | ELG-001, MSG-001 | ELG-001, MSG-001, WTL-001 |
| 3 | ASG-002 | Assignment service: portal | service | ELG-001, MSG-001, WTL-001 | ELG-001, MSG-001, WTL-001 |
| 3 | EVT-004 | Create an event | screen | CON-001 | CON-001, EVT-001, PRV-001, SHF-001 |
| 3 | HRS-001 | Hours service: roster | service | WTL-001 | MSG-001, WTL-001 |
| 3 | POR-001 | Get around the volunteer portal | portal | POR-002 | IDN-001, POR-002, SET-002 |
| 3 | SHF-003 | Shift generation service: calendar | service | - | MSG-001, WTL-001 |
| 3 | SHF-005 | Plan a recurring schedule | screen | CON-001 | CON-001, EVT-001, SET-003, SHF-001, SHF-002 |
| 4 | ASG-004 | Sign up for a shift | portal | POR-001 | ASG-002, ELG-001, POR-001, SHF-007, WTL-001 |
| 4 | HRS-004 | Check people in on the day | screen | CON-001 | ASG-001, CON-001, HRS-001, SHF-003 |
| 4 | IDN-004 | Sign in to the volunteer portal | portal | POR-001 | IDN-001, POR-001 |

Within a round, start the cards on the critical path first: MSG-001, ELG-001, and POR-002, then
WTL-001 and POR-001, then ASG-002 and HRS-001. SHF-004, SHF-005, and EVT-004 come next so the Console
half of the flow shows early.

## What runs in parallel

- **One owner per file.** The validator rejects two cards that own the same path (a catch-up card may
  change the files of the cards it covers). Each screen owns its own folder, labels file, screen
  file, and article. Permission sets, labels, and navigation are assembled from per-module
  fragments. CON-001 and CON-002 split the Console shell. POR-002 owns the portal's entry point and
  `App.tsx`; POR-001 plugs in through `src/routes.tsx`. MSG-001 and MSG-007 each own their own
  service class, because the Sends part was split.
- **Builders** work from the generated interfaces, stubs, and mocks, so every card of a wave can be
  built at once. Only the merge waits for "Merges after".
- **The shared resource is the preview org's deploy lock.** Every card's fast lane check deploys and
  tests in `pwv-preview` while holding it, so the lock time per card decides how many builders help.

## The critical path

At the nominal pace (1.25 hours to build a card with its own tests, 0.15 hours of local checks, then
about 5 minutes holding the lock to deploy and test):

- **Portal**: POR-002 (1.5 h) → POR-001 (1.5 h; merges after IDN-001) → ASG-004 (1.5 h) ≈ **4.5 h**.
- **Services**: MSG-001 or ELG-001 (1.5 h) → WTL-001 (1.5 h) → ASG-002 (1.5 h) → ASG-004's merge
  ≈ **4.5 h**.

MSG-001 is now smaller (two operations), which shortens the services chain. POR-002 put the portal
scaffold on the critical path; it is the card to watch.

## Estimate

### The slice

**About 7.5 hours of agent time from the first card to the maintainer clicking the whole flow**,
with 8 builders. The range is 5 to 12 hours.

1. Simulated on the real card graph (each card starts when its `depends_on` cards have merged, and
   merges after its "Merges after" cards, one at a time through the deploy lock):

   | Pace | Builders | Slice merged |
   | --- | ---: | ---: |
   | fast (0.75 h build) | 8 | 3.7 h |
   | nominal (1.25 h build) | 5 | 7.5 h |
   | nominal | 8 | 5.7 h |
   | nominal | 16 | 4.9 h |
   | slow (2 h build) | 8 | 8.7 h |

2. **Retries**: about 1 card in 7 needs a second try (half an hour more, and a second turn at the
   lock): +0.5 h at 8 builders (6.3 h).
3. **Sharing builders and the lock with the rest of wave 1**: the slice cards go first, but the lock
   is shared: about +1 h (7.2 h in the whole-board simulation).
4. **Final click-through** and fixes: about 1 h. Total ≈ **7.5 h** (fast about 5 h, slow about 12 h).

Before the fast lane, the plan said about 10 hours with three `ci:local` gates at once; the per-card
org gate was the bottleneck. It is gone, and the lock costs about 5 minutes a card.

### A working app: every golden journey clickable

**About 35 hours with 8 builders; about 22 hours with 16.** "Working" means all 162 Movement 1 build
cards merged and deployed to the preview org, so every screen and portal page runs on live services,
then a last `--full` run and a click-through of every journey. Catch-up cards are not in it.

| Pace | Builders | Lock per card | All 162 merged | Plus final `--full` and click-through | Total |
| --- | ---: | ---: | ---: | ---: | ---: |
| fast | 8 | 5 min | 20.6 h | 3 h | about 24 h |
| nominal | 8 | 5 min | 30.8 h | 4 h | **about 35 h** |
| slow | 8 | 5 min | 46.3 h | 5 h | about 51 h |
| nominal | 16 | 5 min | 18.2 h | 4 h | about 22 h |
| slow | 16 | 5 min | 23.8 h | 5 h | about 29 h |
| nominal | 8 or 16 | 12 min (deploy everything) | 41.5 h | 4 h | about 46 h |

The arithmetic at the nominal pace, 8 builders:

1. **Builders**: 162 cards × (1.25 h build + 0.15 h checks) = 227 builder-hours, plus retries (about
   24 cards × 0.5 h = 12 h) = 239 builder-hours ÷ 8 = **30 h**. This is the bound with 8 builders.
2. **The deploy lock**: 162 × 5 min = 13.5 h, plus retries (2 h) and the sync after each merge round
   (about 14 rounds × 9 min = 2 h) = **17.5 h**. This is the floor for any number of builders; with
   16 builders the lock is the bound.
3. **Merge tiers**: the slice (about 4.5 h on its critical path), then five merge tiers below of
   about 1.5 h each = about **12 h**.
4. The largest is 30 h; the simulation, with the real graph, gives 30.8 h. Add the last `--full`
   round with fixes (about 2 h) and a click-through of every journey (about 2 h): **about 35 h**.

What moves it:

- **Deploy only what changed.** `--fast` deploys the changed metadata, not every package. A full
  deploy per card (about 12 minutes under the lock) makes the lock the bound at about 41 h whatever
  the number of builders.
- **Builders**: past about 14, more builders do not help; the lock does. A second preview org with its
  own lock would.
- **Failing rounds**: a bisect costs one to three `--full` runs (about 1 h each). They run beside the
  builders, but the dropped card goes back to its builder.
- **Card size**: HRS-001 (7 operations), SHF-003, and ASG-002 are the big ones. Split by contract part
  if one fails twice.

## Deploying to the preview org

**Rule: every card is deployed to `pwv-preview` when its fast lane check passes, and main is synced
after each merge round.**

1. Each card's `--fast` run deploys only what it changed, under the lock, and runs its own tests
   there. It does not reload sample data.
2. After a round's `--full` run passes and the round merges, the integrator syncs the preview org with
   main: `npm run ci:local -- --fast --org pwv-preview --deploy-all`. After POR-002, the first portal
   deploy also needs the site activated once (D7, step 4).
3. Never run the regression runner against `pwv-preview`. With `--org`, it reloads sample data with
   `--reset`, which deletes what the sample data tool made, and the scripts create test records.
4. Reload sample data only with the maintainer's OK.
5. Keep the demo records safe: the program, event, shifts, and test contact are made by hand, not by
   the sample data tool, so a reset never deletes them (D7).
6. A card that renames, removes, or changes a picklist brings its own data fix for records already in
   the preview org.
7. Smoke-check without writing data: open Console Home, the new card's screen, and (after POR-001) the
   portal home page, and confirm no 501 "not built yet" answers.
8. Send the maintainer one line: what is new and the link to try it.
9. Watch the preview org's expiry date and raise it a week ahead.

If a sync fails, the line stops for the preview org only. The next round waits until it is fixed or
the card is reverted (build rule 10).

## The maintainer's click path (when the slice is done)

Before starting: D7 is done (the test contact, deliverability on, the site active).

1. Open the Console: `{{org}}/app/c__PW_Console#/`. Home shows the tasks and any drafts.
2. **Start a new program** (`#/programs/new`): name it, add one role (for example "Packer"), and
   publish it.
3. **Create an event** (`#/events/new`): pick the program, set today's date and place, and add one
   free ticket type "General". Publish it.
4. **Plan a recurring schedule** (`#/schedules/new`): pick the program, then its role (A1), then the
   event (A2), today's weekday, a start of today, one week, and 2 people. Press Stop once to see the
   draft saved on Home, open it again, and publish. Today's shift is created on the event.
5. Open the portal sign-in page: `{{site}}/#/sign-in`. Enter the test contact's email. The sign-in
   email arrives in the test inbox; its link signs in.
6. **Sign up for a shift** (`{{site}}/#/shifts`): find today's shift in the open shifts (A3) and sign
   up. The confirmation email arrives.
7. Back in the Console, **Today** (`#/today`): pick today's shift, click Check in next to the test
   contact, then Close out shift.
8. The close-out summary shows the hours recorded. The Assignment record shows Hours and Hours
   Status.

## After the slice: merge after services

137 build cards remain. Builders take them by dependency wave, as the board says (wave 1: 31 left,
then 76, 38, and 4). The **merge** order follows D6: each card merges after the cards that build what
it calls, so screens arrive with their services. Grouped by how deep that chain is:

| Merge tier | Cards | Services | Screens, pages, LWCs, reports |
| ---: | ---: | --- | --- |
| 1 | 57 | CHP-005, DRQ-001, DRQ-002, ELG-002, EVT-002, GRP-001, GRP-002, GRP-003, HRS-002, IDN-002, IDN-006, IMP-001, INC-001, INC-002, INS-002, INS-003, INT-001, KSK-001, KSK-002, KSK-003, MAT-001, MAT-002, MIG-001, MIG-002, MSG-002, MSG-003, MSG-007, PLC-001, PRV-002, PRV-003, PRV-004, REC-002, RET-001, RET-002, SCR-001, SCR-002, SET-001, SWP-001, TRN-001, TRN-002, WVR-001, WVR-002 | ASG-003, ASG-006, ASG-007, ASG-008, EVT-007, HRS-008, HRS-012, IMP-005, PRV-005, RET-005, SET-005, SHF-006, WTL-002, WTL-003, WVR-006 |
| 2 | 65 | CHP-001, EVT-003, IMP-002, INT-002, REC-001, SWP-002 | ASG-005, ASG-009, DRQ-003, DRQ-004, ELG-003, EVT-005, GRP-004 to GRP-009, HRS-006, HRS-007, HRS-009, HRS-011, IDN-003, IDN-005, IMP-003, INC-003 to INC-006, INS-005, INS-006, INT-003, KSK-004 to KSK-006, MAT-003 to MAT-005, MIG-003, MIG-004, MSG-004 to MSG-006, PLC-002 to PLC-004, PRV-006 to PRV-009, REC-004, RET-003, RET-004, SCR-003 to SCR-006, SET-004, SWP-004, TRN-003 to TRN-005, WVR-003 to WVR-005 |
| 3 | 11 | HRS-003 | CHP-002, CHP-003, CHP-004, EVT-006, IMP-004, INT-004, INT-005, INT-006, REC-003, SWP-003 |
| 4 | 3 | INS-001 | HRS-005, HRS-010 |
| 5 | 1 | - | INS-004 |

Within a tier, merge the cards with the longest chain behind them first: HRS-002 (seven cards wait on
it), HRS-003, MSG-003, ELG-002, and EVT-002 extend the slice's flow, so they lead tier 1. A screen
whose services are not merged yet waits in its tier; its builder moves on to the next card.

## Card changes on this branch

- **Tooling**: optional card fields `slice` and `priority`, and a validator rule for a slice's merge
  order; a new section `catchup` with `covers`, and validator rules that every card not done is
  covered by exactly one catch-up card (`tools/generators/contracts/lib/tasks.ts`, `cardRules.ts`,
  `board.ts`; `score/tasks/README.md`). `scripts/ci-local.sh` gains `--fast` (alias `--slice`),
  `--card`, `--deploy-all`, and `--lock-wait`.
- **Contracts and model**: A1 (`RoleSummary`, `ProgramView.roles`), A2 (`ShiftPatternDraft.eventId`,
  Shift Pattern `PW_Event__c`; preview and publish read Event, publish 5 SOQL), A3 (Openings part,
  `listOpenShifts`, `OpenShiftQuery`, `OpenShiftView`); the messaging Sends part split into Sends and
  Broadcasts; the portal identity Login part with `loginLargeOrg`.
- **New cards**: CON-002, SHF-007, POR-002, IDN-006 (after the slice), MSG-007 (after the slice), 29
  catch-up cards, and CON-004.
- **Changed cards**: CON-001, EVT-004, EVT-006, HRS-004 (the first commit on this branch); SHF-001 and
  SHF-002 (A1, A2); SHF-005 (roles of the chosen program, "Which event" step, priority 3); ASG-004
  (open shifts through SHF-007); MAT-001 (out of the slice); POR-001 (depends on POR-002; done only
  after the RT-06 retag); MSG-001 (only `sendTemplated`, `releaseHeldSends`, `PW_HeldSendJob`, and the
  new `PW_MessagingSendsSystem` for guest-context sends); SET-003 (owns `score/model/platform.yaml`,
  only for `PW_Wizard_Draft__c.PW_State_Json__c`).
- The RT-06 row in `docs/security/m0-red-team.md` names IDN-006 as the fix; the scripts stay tagged
  POR-001 until the red team moves them.
- Regression skeletons of the changed and new cards were regenerated (none had been started).

Movement 1 now has **192 cards: 162 build cards, 29 catch-up cards, and CON-004** (194 with the two
Movement 0 example cards).

## Not made here

- **CLAUDE.md** still describes `npm run ci:local` as the per-merge gate (build rules 7 and 9, and
  standing rule 13). It needs the maintainer's edit to mention the fast lane, or it can wait for
  CON-004, which restores what it says.
- **Splits for speed**: HRS-001 (7 operations) and ASG-002 (5) could split by contract part like
  MSG-001 did. Split only if a first attempt goes over 400 lines (build rule 12).
- **Required custom fields**: no contract describes an org's required fields on Portwood objects, so
  CON-002's custom-fields adapter asks for none. A Setup operation to describe them is a follow-up.
- **`depends_on` tidy-up**: IDN-001 calls `sendTemplated` without depending on MSG-001; SHF-003 calls
  Waitlist and Messaging without depending on them; EVT-001 calls `getSlotStatuses` without depending
  on PRV-001; ASG-001 calls `promoteNext` without depending on WTL-001. The merge rule covers them.
- **The merge rule outside the slice** is the conductor's to apply (D6). The validator checks it only
  for slice cards.

## Risks

- **POR-002 is bigger than a port.** The spike's site may need cleanup to pass Code Analyzer at zero
  and the guest security suite. It is on the critical path; start it first.
- **The portal kit (D1).** If the Console kit imports Console-only pieces, the alias fails and the
  design track must make the kit host-neutral first.
- **Email in the preview org.** Deliverability and the Portwood daily limits can hold the sign-in and
  confirmation emails silently. Check D7 before the demo.
- **The deploy lock.** One preview org serializes every card's deploy and tests. A slow deploy or a
  run killed while holding the lock stops everyone; the waiting run prints the lock folder to clear.
- **Deferred quality.** Until the catch-up cards run, a card can merge without a separately written
  test, a regression script, an article, or a red team pass. The `--full` run each round and the
  catch-up cards are the safety net; the full rules come back with CON-004.
- **One Mac.** The round's `--full` run and every lock-holding check run on the maintainer's Mac. If
  it is offline or busy, merging stops.
