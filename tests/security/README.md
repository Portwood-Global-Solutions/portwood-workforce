# Security tests

The red team's attacks on portal sign-in, kept as regression tests. The findings, and how to set up an org to run these, are in `docs/security/m0-red-team.md` ("How to reproduce").

| Folder | What it holds | How it runs |
| --- | --- | --- |
| `api/` | Live attacks through the portal site, as the site guest user (`node:test`) | `PW_SITE_URL=... PW_TARGET_ORG=... node --test --test-concurrency=1 tests/security/api/` |
| `apex/` | Apex tests for the same findings (`PW_RedTeam*Test`) | `sf apex run test --class-names PW_RedTeamSignInTest --class-names PW_RedTeamSessionTest ...` |
| `harness/` | Small Apex REST classes the live scripts call | Deployed only to a throwaway scratch org |

## Nothing here runs in CI

None of these folders is a package directory in `sfdx-project.json`, and no workflow in `.github/workflows` runs `tests/security/api`. So a red script here can never fail `main`. Run them by hand against your own scratch org when you change sign-in, sessions, rate limits, or the guest user.

## Waiting for a card: `test.todo`, for an open finding only

A live script may be held back only when its finding is still Open in `docs/security/m0-red-team.md` and a card that is not built yet owns the fix. Mark it `test.todo`, with the finding and the card in its title (the card tag is the one the regression skeletons use):

```ts
test.todo('[RT-06] the large org mode login endpoint must rate-limit repeated failures @card:POR-001', async () => {
```

`node --test` still runs a todo script and shows its result, but a failure does not fail the run. Today the two `[RT-06]` scripts wait for card POR-001 (the real large org mode login resource; the rules are in `docs/decisions/0001-portal-framework.md`, follow-up F1). Every other script must pass.

`npm run generate:check` (and `npm run generate`) runs `tools/generators/security-todo/index.ts`, which reads the scripts with the TypeScript parser and fails when:

- a todo script names no finding (`[RT-nn]`) or no card (`@card:<ID>`), or its finding is not Open in the report's findings table, or that finding's row does not name the card, or the card is not in `score/tasks`;
- the card is marked `status: done` while the script is still todo. When you finish POR-001, change the two `[RT-06]` scripts to plain `test(...)`, drop the tag, and make them pass;
- a script, or part of one, is skipped any other way: `.skip` or `.only`, a `skip`, `todo`, or `only` option with any value (a variable too), options that are not written inline, a `return` in a test's body, or `t.skip()`, `t.todo()`, or `t.runOnly()`;
- a command line that runs these scripts, in `package.json`, a CI workflow, `scripts/`, or the security docs, picks only some of them with a name, skip, or grep pattern, `--test-only`, or `NODE_OPTIONS`.

Keep reviewing every change to this folder as well: no check can prove a test still tests what it says.

Its own tests: `npm run test:security-todo` (GitHub CI and `npm run ci:local` run them).
