# Security tests

The red team's attacks on portal sign-in, kept as regression tests. The findings, and how to set up an org to run these, are in `docs/security/m0-red-team.md` ("How to reproduce").

| Folder | What it holds | How it runs |
| --- | --- | --- |
| `api/` | Live attacks through the portal site, as the site guest user (`node:test`) | `PW_SITE_URL=... PW_TARGET_ORG=... node --test --test-concurrency=1 tests/security/api/` |
| `apex/` | Apex tests for the same findings (`PW_RedTeam*Test`) | `sf apex run test --class-names PW_RedTeamSignInTest --class-names PW_RedTeamSessionTest ...` |
| `harness/` | Small Apex REST classes the live scripts call | Deployed only to a throwaway scratch org |

## Nothing here runs in CI

None of these folders is a package directory in `sfdx-project.json`, and no workflow in `.github/workflows` runs `tests/security/api`. So a red script here can never fail `main`. Run them by hand against your own scratch org when you change sign-in, sessions, rate limits, or the guest user.

## Waiting for a card: `test.todo`, tagged `@card:<ID>`

A live script whose fix belongs to a card that is not built yet is marked `test.todo`, with the card in its title, the same tag the regression skeletons use:

```ts
test.todo('[RT-06] the large org mode login endpoint must rate-limit repeated failures @card:POR-001', async () => {
```

`node --test` still runs a todo script and shows its result, but a failure does not fail the run. Today the two `[RT-06]` scripts wait for card POR-001 (the real large org mode login resource; the rules are in `docs/decisions/0001-portal-framework.md`, follow-up F1). Every other script must pass.

`npm run generate:check` (and `npm run generate`) runs `tools/generators/security-todo/index.ts`, which fails when:

- a card is marked `status: done` in `score/tasks` while a script that names it is still `test.todo`. When you finish POR-001, change the two `[RT-06]` scripts to plain `test(...)`, drop the tag, and make them pass;
- a todo script names no card, or a card that is not in `score/tasks`;
- a script is skipped any other way: `test.skip`, `test.only`, a `skip`, `todo`, or `only` option, or `t.skip()`.

Its own tests: `node --test tools/generators/security-todo/security-todo.test.ts`.
