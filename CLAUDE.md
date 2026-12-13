# Portwood Workforce: standards for every agent

Portwood Workforce is a free, open-source volunteer, workforce, and event management app for Salesforce, shipped as unlocked 2GP packages with no namespace under Apache 2.0. Many agents build it in parallel from one machine-readable **score** (`score/`). This file is the contract every agent follows. If a task card disagrees with this file, this file wins; ask the conductor.

## Standing rules (these win over everything)

1. **No AI in the app.** No Einstein, Agentforce, prompt templates, LLM calls, or AI components. Matching and scoring are deterministic Apex. Remove any AI scaffolding a Salesforce template generates (for example the Agentforce conversation client in the React template).
2. **No external connections or callouts.** No `HttpRequest`, Named Credentials, remote site settings, CDNs, web fonts, analytics, reCAPTCHA, or social scripts. The only exception is the optional, off-by-default Email Connectors package (`force-app/email-connectors`, SendGrid and Resend). Provider slots (background checks, payments, donations, stipends) publish platform events and take results through invocable actions; they never call out.
3. **Fits the 10 free Power of Us licenses.** Enterprise Edition features only. No paid SKUs, no CRM Analytics, no Tableau, no Shield requirement. Standard Reports and Dashboards only. Volunteers, attendees, and shift leads never need a Salesforce license.
4. **Unlocked packages, no namespace, `PW_` prefix on every component** (objects, fields, classes, triggers, LWCs as `pw…`, permission sets, labels, custom metadata, platform events, flows, reports, folders). Apache 2.0.
5. **Stands alone.** No dependency on NPSP, Nonprofit Cloud, or Volunteers for Salesforce, and no reference to their types in code. Where they exist, use dynamic queries guarded by describe checks. Must install cleanly beside them.
6. **React for the Console and the portal** (Salesforce Multi-Framework UIBundles); **LWC** for record pages, quick actions, and Flow screens. If the guest spike shows React cannot serve guest users, portal pages fall back to LWC on an LWR site with no change to Apex.
7. **Two identity modes.** Small org mode (magic link, guest pages, no Salesforce user) and large org mode (Experience Cloud logins). Every portal entry point resolves the volunteer through `PW_IdentityResolver` and never checks which mode is on.
8. **Guided by default.** Every task done more than once is a wizard on the shared wizard engine: one question per step, a one-line hint, plain words (grade 6 or lower), one blue button to go, one red Stop button that saves a draft, Back as a plain link, a review step before Publish, smart defaults, errors shown on the step in plain words.
9. **Code Analyzer reports zero.** Every engine, every severity, on every pull request and on main. Fix the code. Never disable a rule, lower a severity, or add a suppression comment (`NOPMD`, `code-analyzer-suppress`, `eslint-disable`, `@SuppressWarnings`) to get to zero. A change to `code-analyzer.yml` needs Dave's approval through the conductor. Note: PMD's ProtectSensitiveData flags any custom field (not EncryptedText) whose API name contains, as a case-insensitive substring, words such as SIGN, KEY, CODE, PASS, ACCESS, AUTH, CERT, CRED, TOKEN, HASH, SALT, SECRET, SESSION_ID, PUBLIC, PRIVATE, TRUE, FALSE, BASIC, ENCRYPT, REFRESH, COOKIE, SSN (full list in `tools/code-analyzer/README.md`). So `PW_Assignment__c`, `PW_Signed_On__c`, `PW_Postal_Code__c`, `PW_Passing_Score__c`, and `PW_Public__c` all fail. Choose names that pass (for example `PW_Booking__c`, `PW_Accepted_On__c`, `PW_Zip__c`, `PW_Minimum_Score__c`, `PW_Show_On_Portal__c`, `PW_Session_Digest__c`) rather than suppressing. Only the API name changes: labels, help text, and every screen keep the familiar words (an object `PW_Booking__c` is still labeled "Assignment"; `PW_Zip__c` is labeled "Postal Code"; `PW_Minimum_Score__c` is labeled "Passing Score").
   **AppExchange bar (Dave, Dec 13):** treat Code Analyzer as if Portwood were going through the AppExchange security review. `npm run scan` runs the Recommended, Security, and AppExchange rule sets plus PMD, CPD, Salesforce Graph Engine (path-based Apex checks), Flow, ESLint, RetireJS (dependency vulnerabilities), regex, and the built-bundle `uibundle` scan, all at zero. Every run writes HTML and CSV reports to `reports/code-analyzer/` (gitignored); each release attaches them, as a security review submission would.
10. **One test data factory.** Every Apex test class gets its records from `PW_TestDataFactory` (generated from the score); every React test gets data from the shared fixtures module (`force-app/core/main/default/uiBundles/PW_Console/src/test/fixtures`, generated). A custom Code Analyzer rule flags record inserts in any test class other than the factory.
11. **Tests planned with each feature.** Every task card carries its test plan, written before its code, by a different agent than the builder.
12. **Every feature ships with a how-to knowledge article** in `docs/how-to/`, using `docs/how-to/_TEMPLATE.md`: each step in order, a screenshot of every step taken from the scratch org, and click-through links that open the exact screen in the org and link to the next article. Articles ship inside the package as in-app help (no outside connection) and publish to the docs site. The Playwright journey runs retake the screenshots so they never go stale. A feature is not done until its article is merged and the in-app help panel links to it.

13. **Every feature is testable through a script, to catch regressions.** Beyond the scratch org testing environment, each feature gets regression scripts, written with its test plan before its code: a Playwright flow through its React or LWC screens and an API-level script against its services, both tagged with the task card ID (`@card:<ID>`). `npm run regression -- --card <ID>` runs one feature and `npm run regression` runs the whole suite, against a fresh scratch org seeded through `PW_TestDataFactory` and the sample data generator. The maintainer's local `npm run ci:local` runs the scripts for the features a change touches, and `npm run ci:local -- --full` runs the full suite; a red script blocks the merge. The same Playwright runs capture the how-to article screenshots.

14. **Name**: the product is **Portwood Workforce** (packages Portwood Workforce, Portwood Workforce Portal, Portwood Workforce for DocGen, Portwood Workforce Email Connectors). Keep volunteer words where they describe the domain: volunteers as people, Volunteer Status, the Volunteers list, "Volunteers for Salesforce" (V4S). Keep the shift, assignment, and hours model general enough that a non-volunteer worker (for example paid staff) could be added later without a rewrite: no volunteer-only assumptions baked into object or service names for Shift, Assignment, Time Entry, Role, or Eligibility.

## The 16 build rules

1. Contracts before code. No builder starts until the contracts it uses are merged; consumers code against interfaces and generated mocks.
2. Tests before code, by a different agent. Builders may add tests, never weaken one.
3. One test data factory (above).
4. Every feature testable through a script (standing rule 13): a UI flow and an API script per feature, tagged with its card ID, run on every PR that touches it and in full in the merge queue.
5. Every file has one owner: the task card lists the files it may change; CI rejects a PR that touches others.
6. Small tasks: one module slice, about 400 changed lines at most, with its own tests.
7. The checks are the judge. GitHub CI runs the static checks on every pull request and in the merge queue (format, lint, types, generator drift, contracts, acceptance, docs, Vitest and builds, Code Analyzer at zero). The maintainer's local `npm run ci:local` on a fresh scratch org is the judge for org-backed checks: deploy, Apex tests with 90%+ coverage on changed classes, the guest security suite when guest code changes, and the touched cards' regression scripts. GitHub CI never signs in to a Salesforce org, because the Dev Hub is a production org (Dave, Dec 13; `docs/build/org-checks.md`).
8. Code Analyzer stays at zero (above).
9. Before merging, the maintainer re-validates the combined changes in a fresh scratch org with `npm run ci:local` (`--full` for releases and multi-branch merges); the merge queue re-runs the static checks.
10. Stop the line: if main goes red, merges pause until it is fixed or reverted.
11. No skipped tests. Fix flaky tests; never skip, disable, or delete them.
12. Bounded retries: three CI attempts per card, then the conductor splits or reassigns.
13. Fresh eyes: reviewers and the red team get the code and the score, never the builder's reasoning.
14. Rehearsal (run locally by the maintainer before each release, not on a schedule in GitHub): build beta versions from main, install into fresh orgs (plain, with NPSP, with DocGen), run every golden journey.
15. Upgrades from day one: each rehearsal upgrades the previous install.
16. Every feature ships with its how-to article (above).

## Models and effort for agents

Every agent runs on Claude Opus 5.5 with effort set explicitly:

- **xhigh**: conductor, architects, platform, design system, red team.
- **high**: service, screen, LWC, and report builders; test writers; reviewers; data and performance; docs; integrator.

## Repository layout

| Path | What | Package |
| --- | --- | --- |
| `score/model/*.yaml` | Objects, fields, picklists, relationships, sharing, field access per permission set, sample-data rules | source of truth |
| `score/contracts/*.yaml` | Service operations: inputs, outputs, errors, callers (staff, guest token, lead token), governor budget | source of truth |
| `score/screens/*.yaml` | Console screens and portal pages | source of truth |
| `score/acceptance/*.feature` | Given/When/Then scenarios per module and golden journey | source of truth |
| `score/design/tokens.json` | Design tokens | source of truth |
| `score/labels/*.yaml` | Every user-facing string, keyed per module | source of truth |
| `score/tasks/*.yaml` | Task cards: goal, inputs, owned files, dependencies, scenarios, test plan, article outline | source of truth |
| `tools/generators/` | Node generators: score to metadata, Apex, TypeScript, factory, fixtures, labels | tooling |
| `force-app/core/` | Objects, Apex frameworks and services, LWCs, the React Console (`uiBundles/PW_Console`), in-app help | Portwood Workforce |
| `force-app/portal/` | Experience site, guest Apex endpoints, the React portal (`uiBundles/PW_Portal`) | Portwood Workforce Portal |
| `force-app/docgen-bridge/` | `PW_DocumentProvider` for Portwood DocGen | Portwood Workforce for DocGen |
| `force-app/email-connectors/` | SendGrid and Resend `PW_EmailProvider`s, off by default | Portwood Workforce Email Connectors |
| `docs/how-to/` | How-to knowledge articles and their screenshots | docs site and in-app help |
| `tests/journeys/` | Playwright golden journeys and screenshot capture | CI |

**Generated files are never hand-edited.** Generator output is committed with a `GENERATED` header naming its source; CI regenerates and fails on any diff. Shared metadata (permission sets, custom labels, app navigation) is assembled from per-module fragments so two agents never edit the same file.

## Apex standards

- **Layers**: thin `PW_*Controller` (`@AuraEnabled`) or `PW_*Action` (`@InvocableMethod`) → `PW_*Service` (all business rules) → `PW_*Selector` (every SOQL query) and `PW_*Domain` (record-level rules called from trigger handlers). One trigger per object (`PW_<Object>Trigger`), logic in `PW_<Object>TriggerHandler` on the `PW_TriggerHandler` framework, bypassable through the `PW_Trigger_Setting__c` hierarchy setting.
- **User mode by default**: `WITH USER_MODE` on SOQL, `AccessLevel.USER_MODE` on `Database` DML. `without sharing` / system mode only in small, named classes for guest endpoints and system jobs (`PW_Guest*`, `PW_*Job`, `PW_*System`), each with a header comment saying why.
- Bind variables always; never build dynamic SOQL from user input. `String.escapeSingleQuotes` is not a substitute for binds.
- Bulk safe: no SOQL or DML in loops; every service method takes collections; tests cover 200 records.
- Errors: throw `PW_Exception` subtypes with a label key; controllers translate to `AuraHandledException` with a plain-language message. Unexpected errors go to `PW_ErrorLog` (platform event, so logs survive rollback).
- Async: Queueable for work after DML (email), Batch plus Schedulable for nightly jobs, each a `PW_*Job` registered in the job catalog.
- Every user-facing string is a custom label from `score/labels`.

## Guest-safe endpoints (portal)

- Portal endpoints are `global` `@RestResource` classes named `PW_Guest*Resource` (Aura calls from a React Experience site return the app's HTML, not data, so `@AuraEnabled` does not work there). They are `without sharing` with a header comment saying why. The guest profile and the `PW_Guest` permission set grant **no object or field permissions and no API Enabled**, only Apex class access.
- The React portal calls them with a plain same-origin `fetch` to `${SFDC_ENV.apiPath}/services/apexrest/portwood/v1/...`, never the Data SDK's `sdk.fetch` (it demands a CSRF token guests cannot get). Logged-in (large org mode) calls send the `X-CSRF-Token` header.
- Magic links carry the key after `#` so it never reaches server logs; the page reads it and removes it from the address bar.
- Site membership for portal users ships as a packaged permission set named in the Network metadata; the Network metadata never sets `newSenderAddress`.
- Every method except the published-content reads (opportunities, events, apply form) starts with `PW_IdentityResolver.resolve(token)` and fails closed. Reads and writes are filtered to records tied to the resolved Contact (or the group, household, or led shifts it may act for).
- Inputs: validate type, length, and format; Ids must belong to the resolved Contact's scope; never trust an Id from the client.
- Outputs: DTOs with explicit field allow-lists; never return SObjects.
- Responses for unknown emails and known emails are identical in content and timing (no enumeration). Rate limits per email and IP via `PW_RateLimiter`.
- Tokens are stored only as SHA-256 digests, compared in constant time, expire, and are revocable.

## React standards (Console and portal)

- TypeScript strict, React 19, Vite, the Salesforce UI bundle SDK. No CDN assets; fonts, icons, and chart libraries are bundled.
- Data access through the generated typed client (`src/api/generated`), which calls Apex contracts or the Data SDK GraphQL. Screens never write raw queries.
- Screens are built first against generated mocks (`src/api/mocks`), then wired to live services.
- All text comes from the generated message catalog (`src/i18n`); no hard-coded strings.
- UI uses only the Portwood component library (`src/ui`) and the wizard engine (`src/wizard`); styles use the CSS variables generated from `score/design/tokens.json`.
- WCAG 2.1 AA: labels on every control, keyboard-only operable, visible focus, color never the only signal (every button has words and an icon).
- Tests: Vitest and Testing Library with data from the shared fixtures; every wizard gets the blue-button test (required answers only, blue button only, reaches Publish).

## LWC standards

- `pw` prefix (`pwVolunteerSummary`), exposed to Lightning App Builder with design properties, SLDS styling hooks set from the tokens, Jest tests with the accessibility rules, labels for every string, an "Open in Console" deep link.

## Git and pull requests

- Work in your own git worktree on a branch named `m0/<track>` (Movement 0) or `<CARD-ID>-<slug>`. Never commit to `main` directly; merge through pull requests.
- Never commit credentials, auth URLs, org usernames or Ids, local machine paths (home folders), `.sf/` state, or the internal plan folder. Use repo-relative paths in every public file.
- **Copyright and authorship**: the copyright holder is always Portwood LLC (`Copyright 2026 Portwood LLC`), never a person. Never put a personal name in a copyright line, file header, `author` field, package metadata, or docs byline. New source files need no header; if one is used, it names Portwood LLC and Apache 2.0.
- **Contacts**: security reports go to `security@portwood.dev` (and GitHub private security advisories); Code of Conduct reports go to `hello@portwood.dev`. Use only these in public files.
- Commit messages: imperative subject, body explains why; sign off (`git commit -s`) for the Developer Certificate of Origin.

## Definition of done (every task card)

Acceptance scenarios pass in a scratch org; the feature's regression scripts (UI flow and API script, tagged with the card ID) exist, were written before the code, and pass; 90%+ coverage on changed Apex with 200-record bulk tests; every test uses the factory or fixtures; Code Analyzer at zero with nothing suppressed; Prettier and ESLint clean; a fresh generator run changes nothing; every string is a label; every task screen is a wizard that passes the blue-button, keyboard-only, and plain-language checks; the how-to article with step screenshots and click-through links is merged and linked from in-app help; a reviewer approves (and the red team for portal-facing code); the merge queue passes.
