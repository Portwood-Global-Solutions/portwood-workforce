# Regression scripts

Every feature is testable through a script, so later work cannot quietly break it (CLAUDE.md standing
rule 13, build rule 4). Each task card names two scripts in `test_plan.regression`:

| Script | Path                                              | Runs in Playwright project | What it drives                                                                |
| ------ | ------------------------------------------------- | -------------------------- | ----------------------------------------------------------------------------- |
| API    | `tests/regression/api/<module>/<CARD-ID>.spec.ts` | `regression-api`           | The card's Apex REST resources, through an authenticated request context      |
| UI     | `tests/regression/ui/<module>/<CARD-ID>.spec.ts`  | `regression-ui`            | The card's Console screens or portal pages, in Chromium, logged in via frontdoor |

Every test title ends with `@card:<ID>`, so one card's tests can be picked out of the whole suite.

## Running them

```bash
npm run regression -- --fresh                       # new scratch org: build, deploy, seed, run all, delete
npm run regression -- --fresh --keep --alias my-org # the same, and keep the org for re-runs
npm run regression -- --org my-org                  # an org that already has core and portal deployed
npm run regression -- --card CON-000 --org my-org   # one card (or --card CON-000,PLAT-000)
npm run regression -- --org my-org --project api    # only the API scripts (or ui)
```

`--fresh` creates a scratch org from `config/project-scratch-def.json` for one day, using the Dev Hub
named by `--dev-hub`, `PW_DEV_HUB`, or the Salesforce CLI's default Dev Hub. It builds the Console and
the portal, deploys `force-app/core` and `force-app/portal`, then `force-app/scratch-only` (metadata
the package leaves out, such as the Change Data Capture channel member for provider requests; A34),
runs every local Apex test with the coverage gate (`scripts/ci/apex-tests.ts`; skip it with
`--no-apex`), assigns the `PW_Admin` permission set group and the `PW_Demographics` permission set,
makes the staff persona users (below), gives the portal site's guest user the `PW_Guest` permission
set if it lacks it (Apex class access only, as the install steps do), loads the sample data at the
regression size (`npm run seed -- --target-org <alias> --size regression`), runs the nightly hours
rollup (`PW_HoursRollupJob`) once so Contact totals are filled, runs the scripts, and deletes the org
unless you add `--keep`. Without `--fresh` the runner uses `--org`
(or `PW_TARGET_ORG`), runs the Apex tests only when you add `--apex`, assigns the admin access if it is missing, and reloads the sample data
with `--reset`. Add `--no-seed` to skip the load.

The runner prints a summary per project (passed, failed, fixme) and how long each phase took. The
HTML report is in `reports/regression/html/index.html`; git ignores `reports/`. Traces, videos, and
failure pictures are off, because they could hold a session, a username, or an org Id.

## Where they run

GitHub CI never signs in to a Salesforce org: the Dev Hub is the maintainer's production org, and no
standing sign-in to it exists outside the maintainer's machine. So the org-backed runs are local
(docs/build/org-checks.md):

- **Before a merge**: `npm run ci:local` leases a fresh scratch org, and `scripts/ci/changed-cards.ts`
  lists the cards whose files (`files` and `test_files` on the card) or regression scripts the change
  touches; the run then calls `npm run regression -- --card <those IDs> --org <that org>`. The pull
  request template has a box for it.
- **The full suite**: `npm run ci:local -- --full`, or `npm run regression -- --fresh`.
- **During the Movement 1 fast lane**: cards merge without running their scripts; each merge round's
  `npm run ci:local -- --full` runs the whole suite, and each module's catch-up card fills in the
  scripts (`docs/build/org-checks.md`, "The Movement 1 fast lane").
- **Static checks, in GitHub CI on every pull request and in the merge queue**: `node tools/generators/regression/index.ts --check` fails when a spec a
  card names is missing, when a `@card:<ID>` scenario has no test with the same title in that card's
  spec, when a card marked `status: done` still has a `test.fixme` or `test.skip`, or when a spec under
  `tests/regression/{api,ui}/` belongs to no card.

A red script fails the check, and a failed check blocks the merge.

## Skeletons and `test.fixme`

`node tools/generators/regression/index.ts` (also run by `npm run generate`) writes a skeleton for
every spec a card names that does not exist yet. A skeleton holds one `test.fixme` per scenario tagged
`@card:<ID>` in `score/acceptance`, titled `<scenario name> @card:<ID>`, with the scenario's Given,
When, and Then steps as comments. A scenario goes to the API spec when it is tagged `@api`, to the UI
spec when it is tagged `@ui`, and to the API spec when it has neither tag.

- **A skeleton never fails.** Playwright reports a `fixme` as skipped by design, and the runner counts
  them separately as "fixme (not built yet)".
- **This is not skipping tests.** Build rule 11 forbids skipping a test that exists for code that
  exists. A `fixme` here marks a scenario whose feature is not built yet: the test plan is written
  before the code (build rule 2), so the test's title and steps exist first. The card's builder turns
  every `fixme` into a real test as part of the card.
- **Done means no fixme.** When a card is marked `status: done` in `score/tasks`, the check above
  fails if its specs still hold any `test.fixme` or `test.skip`.
- **The generator never overwrites a spec.** It only writes missing files. When a scenario is added
  to a card whose spec already exists, `--check` prints the `test.fixme` block to paste in.
- **Keep the titles.** The check matches titles exactly. Change a title only by changing the
  scenario name in the feature file and the card together.

## Writing a script

Start from the examples, which are real tests on features that already work (Movement 0 example cards,
`example: true` in `score/tasks`):

- `api/platform/PLAT-000.spec.ts` (PLAT-000): the generated portal REST resources answer in plain
  JSON. It checks the labeled error shape (exactly `labelKey` and `message`, the message from
  `score/labels`), that no HTML or stack trace comes back, that `PW_IdentityResolver` refuses a missing
  or forged session, and that a call with no Salesforce session is refused.
- `ui/con/CON-000.spec.ts` (CON-000): the Console's demo "New shift schedule" wizard, run with the blue
  button alone, checked on the review step, and run with the keyboard alone.

Helpers in `lib/`:

| File          | What it gives you                                                                                                                                                                                                                  |
| ------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `fixtures.ts` | `test` and `expect`, with `org` (a page logged in through frontdoor, from `tests/journeys/lib/org-auth.ts`) and `orgApi` (`request` with the org session, `anonymous` with none); `asPersona(name)` and `guest` (below); `apexRest('<module>/<operation>')` for paths |
| `console.ts`  | `openConsole(page, org, '<route>')` opens `{{org}}/app/c__PW_Console#/<route>`                                                                                                                                                 |
| `wizard.ts`   | `runBlueButton` and `runKeyboardOnly` drive any wizard on the shared engine, as the Vitest harnesses do on the mocks                                                                                                                |
| `labels.ts`   | `label(key, params)`, `errorLabel('PW_Error_...')`, and `labelPattern(key)` read the words from `score/labels`, so scripts never copy user-facing text                                                                           |
| `personas.ts` | `PERSONAS`, `ensurePersonas(alias, { names })` (the runner calls it), `persona(name)`, `personaAlias(alias, name)`. The `asPersona` fixture uses it                                                                                     |
| `portalSession.ts` | `siteBase(api)`, `guestContext`, `portalSession(guest, contactId)` and `issueSignInLink(contactId)` (the sign-in Messaging double). The `guest` fixture uses it                                                                   |

Rules for every script:

- Get data from the sample data the runner loads (`tools/sample-data`, regression size), or create it
  through the card's own operations. Never insert records some other way.
- A UI script for a user-facing card also takes its article's screenshots with `captureStep`
  (`tests/journeys/lib/capture.ts`).
- Never print, log, or attach a session, a login address, a username, or an org Id. The fixtures keep
  the session inside the request context and open the frontdoor address from inside the page, so
  neither shows up in a report.
- A scratch org sends at most 15 emails a day. A script or Apex test that sends more (a 200-person
  wave, a broadcast) registers a Messaging double with `PW_ServiceRegistry.setOverride` and checks the
  sends it was handed; it never counts on real email arriving. Scripts that need a sign-in code read it
  from that double too (PLT-012).

## Acting as a staff persona (PLT-012)

Scenarios start with a named staff user. The runner makes one active Standard user per persona, each
with exactly its own Portwood permission set group, and reuses them on later runs:

| Persona             | Permission set group      |
| ------------------- | ------------------------- |
| `Adrian Admin`      | `PW_Admin`                |
| `Casey Coordinator` | `PW_Coordinator`          |
| `Sam Safety`        | `PW_Safety_Officer`       |
| `Erin Events`       | `PW_Event_Staff`          |
| `Lee Lead`          | `PW_Shift_Lead`           |
| `Chris Chapter`     | `PW_Chapter_Coordinator`  |
| `Una Unlisted`      | none (for user-mode checks) |

```ts
test('A coordinator cannot pick an adapter @card:PRV-001', async ({ asPersona }) => {
    const casey = await asPersona('Casey Coordinator');
    const response = await casey.api.request.post(apexRest('console/provider-slots/configureSlot'), { data: { ... } });
    const { page, org } = await casey.page(); // a browser page signed in as Casey, for UI scripts
});
```

- An unknown name fails at once with the list of personas, before any request.
- Sign-in goes through the Salesforce CLI: `sf org create user` keeps each persona's sign-in in the
  CLI's own store under the alias `<org alias>-persona-<key>`, and `asPersona` opens frontdoor or an API
  session for that alias. The users have no password; nothing prints a username or session.
- Usernames are `<key>.<org Id>@persona.example.org` and emails `<key>@persona.example.org`, a reserved
  domain. Making a user sends no email (the org's single-email count does not move).
- **Licenses.** An Enterprise scratch org has 5 Salesforce licenses and the admin holds one. The runner
  makes Adrian Admin, Casey Coordinator, Sam Safety, and Una Unlisted. Erin Events, Lee Lead, and Chris
  Chapter are made the first time a script asks for one; when no license is free, a persona the script
  did not ask for is turned off (Chris, Lee, Erin, Una, then the rest) and turned back on when next
  asked for. A script that needs Erin, Lee, or Chris should run with `--workers 1`.
- Givens that need history ("was paid 590.00 this year") are set up through the card's own operations
  as the right persona, never by inserting records.

## Guest calls and portal sessions (PLT-012)

- `guest` posts to the portal site's own address (found in the org's DomainSite table) with no
  session, so a call reaches a `PW_Guest*Resource` as the real site guest user:
  `await guest.post('provider-slots/getGiveLink')`.
- `portalSession(guest, contactId)` signs a volunteer in (small org mode). The magic-link email is
  replaced by a test double: the admin issues the sign-in challenge through the same core code
  `requestSignIn` uses (`PW_LoginChallengeDomain.issue`), and the double hands the one-time link value
  to the script instead of emailing it; the script trades it through the real public `exchangeLink`.
  No email is sent. `session.post('portal-identity/whoAmI')` adds the session to the body; the session
  key is never returned or printed.
