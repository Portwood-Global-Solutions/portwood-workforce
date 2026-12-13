## What and why

<!-- What this changes and why. Link the issue or task card, for example "Closes #12" or "Card SCH-014". -->

## How I tested it

<!-- Commands you ran and what they showed: scratch org deploy, Apex tests, Vitest/Jest, Code Analyzer, docs lint. -->

- [ ] Ran `npm run ci:local` on a fresh scratch org: passed

## Definition of done

- [ ] The change stays inside the files its task card owns, and is about 400 changed lines or fewer.
- [ ] Acceptance scenarios on the card pass in a scratch org.
- [ ] The feature's regression scripts (a Playwright UI flow and an API script, tagged `@card:<ID>`) exist, were written before the code, and pass: `npm run regression -- --card <ID>`.
- [ ] Changed Apex has 90% or more coverage, with bulk tests of 200 records.
- [ ] Every test gets its data from `PW_TestDataFactory` (Apex) or the shared fixtures (React). No test was skipped, disabled, deleted, or weakened.
- [ ] Code Analyzer reports zero violations at every severity, with no rule turned off and no suppression comment.
- [ ] Prettier and ESLint are clean.
- [ ] `npm run generate` changes nothing; no generated file was edited by hand.
- [ ] Every user-facing string is a label from `score/labels`.
- [ ] Every task screen is a wizard that passes the blue-button, keyboard-only, and plain-language checks.
- [ ] No AI, no callouts or outside connections, no paid add-ons, no NPSP or Nonprofit Cloud types.
- [ ] Guest-facing code: every method resolves the volunteer through `PW_IdentityResolver` and fails closed (or this PR has no guest code).

## How-to article

- [ ] The feature's article is in `docs/how-to/<slug>.md`, made from `_TEMPLATE.md`, and the task card names it.
- [ ] Every step has one sentence of instruction, a screenshot from the scratch org (`npm run docs:screenshots -- --org <alias> --article <slug>`), and an **Open this screen** link to that exact screen.
- [ ] "What's next" links to the next article.
- [ ] `npm run docs:lint` passes (including grade 6 or lower).
- [ ] The in-app help is regenerated (`npm run generate`) and the help panel links to the article.
- [ ] Screenshots show no real names, emails, usernames, or record Ids.

Article: <!-- docs/how-to/<slug>.md, or "none: not user-facing" with the reason -->

## Sign-off

- [ ] Every commit is signed off (`git commit -s`) under the Developer Certificate of Origin.
- [ ] No credentials, login URLs, org usernames or Ids, or local machine paths are committed.
