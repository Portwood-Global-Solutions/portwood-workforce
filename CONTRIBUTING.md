# Contributing to Portwood Workforce

Thank you for helping. Portwood Workforce is free, open source, and built in the open. Bug reports, fixes, features, docs, translations, and testing are all welcome.

Please read the [Code of Conduct](CODE_OF_CONDUCT.md) first. Report security problems privately, as [SECURITY.md](SECURITY.md) explains, never in a public issue.

## Quick start

```bash
git clone https://github.com/<you>/portwood-workforce.git
cd portwood-workforce
npm install
sf org create scratch --definition-file config/project-scratch-def.json --alias pwv-dev --duration-days 7 --set-default
sf project deploy start --target-org pwv-dev
```

The full walk-through, with a picture of every step, is [Set up a Portwood Workforce development org](docs/how-to/set-up-a-development-org.md).

To deploy part of the project, name it by path with `-d`, for example
`sf project deploy start -d force-app/core/hours --target-org pwv-dev`. Do not name metadata with `-m`:
it fails with `ExpectedSourceFilesError` on the `PW_Portal` UI bundle.

## Read these first

- [`CLAUDE.md`](CLAUDE.md) is the rulebook for everyone who changes the code, people and coding agents alike. If anything here disagrees with it, `CLAUDE.md` wins.
- [`.claude/skills/`](.claude/skills/) has short recipes for the common jobs: add a field through the score, write a guest-safe endpoint, build a Console screen, write an acceptance test, and write a how-to article. If you use Claude Code they load on their own; otherwise read them as plain Markdown.

## How the project is built

### The score

Most of Portwood is described in one machine-readable **score** under `score/`: the data model, service contracts, screens, acceptance scenarios, design tokens, labels, and task cards. Generators under `tools/generators/` turn the score into metadata, Apex, TypeScript, the test data factory, test fixtures, labels, and in-app help.

- To change the data model, a contract, a label, or a screen, change the score, then run `npm run generate`.
- **Never hand-edit a generated file.** Each one starts with a `GENERATED` header that names its source. CI runs every generator again and fails if anything changes.

### Work in a branch, in your own worktree

Keep each change in its own git worktree and branch, so parallel work never collides:

```bash
git worktree add .worktrees/<name> -b <CARD-ID>-<short-slug> main
cd .worktrees/<name>
```

Worktrees share one install instead of running `npm install` in each. Install once in one checkout, then
link it from each worktree with `ln -s ../<installed-worktree>/node_modules node_modules`. When a card
adds a dependency, install it once in the shared folder, and every linked worktree has it. For example,
PLT-004's `npm run test:lwc` needs `@sa11y/jest` and `@salesforce/sfdx-lwc-jest`: run
`npm install --no-save @sa11y/jest @salesforce/sfdx-lwc-jest` in the shared checkout until that card
merges, and `npm ci` there after it does. Git shows the `node_modules` link as untracked. Never commit it.

Never commit to `main` directly. Every change lands through a pull request.

Each task card in `score/tasks/` lists the files it may change. Keep your pull request to those files and to about 400 changed lines, with its own tests. If you need to change a file another card owns, say so in the issue or pull request first.

### Tests come first

Every task card carries a test plan, written before the code. Acceptance scenarios live in `score/acceptance/*.feature`.

- Apex tests get every record from `PW_TestDataFactory`. React tests get their data from the shared fixtures module. Do not insert records anywhere else in a test.
- Cover changed Apex at 90% or more, with bulk tests of 200 records.
- Never skip, disable, delete, or weaken a test. Fix a flaky test instead.

### Regression scripts

Every feature also gets two regression scripts, written with its test plan before its code: a Playwright flow through its screens and an API-level script against its services. Tag both with the task card ID (`@card:<ID>`).

```bash
npm run regression -- --card <ID>   # one feature
npm run regression                  # the whole suite
```

They run against a fresh scratch org seeded through `PW_TestDataFactory` and the sample data generator. The maintainer's local org gate (`npm run ci:local`) runs the scripts for the features a pull request touches, and `npm run ci:local -- --full` runs them all. The same Playwright runs take the how-to article screenshots.

### The checks are the judge

A pull request merges only when both kinds of checks are green (see `docs/build/org-checks.md`).

**GitHub CI** runs the static checks on every pull request and again in the merge queue:

1. Prettier, ESLint, and TypeScript;
2. every generator, failing on any difference, and the in-app help check;
3. the contracts, acceptance scenario, and docs lint checks, and the tool tests;
4. Vitest and the build of each UI bundle;
5. Salesforce Code Analyzer, at zero.

**The org-backed checks** run on the maintainer's machine with `npm run ci:local`, because no standing sign-in to the Dev Hub exists outside it. The run:

1. deploys the change to a fresh scratch org;
2. runs the Apex tests (90% or more on changed classes);
3. runs the guest security suite when portal code changed;
4. runs the regression scripts for the features you touched.

The pull request template has a box for it. If `main` goes red, merges stop until it is fixed or reverted.

### Code Analyzer reports zero

Code Analyzer must report zero violations, at every severity, in every engine. Fix the code to get there.

Never disable a rule, lower a severity, or add a suppression comment (`NOPMD`, `code-analyzer-suppress`, `eslint-disable`, `@SuppressWarnings`). Changes to `code-analyzer.yml` need a maintainer's approval.

```bash
sf code-analyzer run --workspace . --view table
```

### The rules that never bend

- **No AI** in the app: no Einstein, Agentforce, prompt templates, or LLM calls.
- **No outside connections**: no callouts, Named Credentials, CDNs, web fonts, or analytics. The optional Email Connectors package is the only exception.
- **Enterprise Edition features only**, so Portwood fits the 10 free nonprofit licenses.
- **`PW_` prefix** on every component; no namespace.
- **No dependency** on NPSP, Nonprofit Cloud, or Volunteers for Salesforce.
- **Every user-facing string is a label** from `score/labels`.

## Every feature ships with a how-to article

A feature is not done until its how-to article is merged and the in-app help panel links to it.

Each article lives in `docs/how-to/<slug>.md`, starts from [`docs/how-to/_TEMPLATE.md`](docs/how-to/_TEMPLATE.md), and has:

- every step in order, each with one plain sentence of instruction;
- a screenshot of every step, taken from a scratch org by the capture run (`npm run docs:screenshots -- --org <alias> --article <slug>`), never by hand;
- a click-through link on every step that opens that exact screen in the org;
- a link to the next article.

Articles are written in plain words at grade 6 or lower. `npm run docs:lint` checks all of this. See [the writer's guide](docs/how-to/README.md) for the details.

## Commits and sign-off

We use the [Developer Certificate of Origin](https://developercertificate.org/) (DCO) instead of a contributor license agreement. Sign off every commit to say you wrote it or have the right to submit it:

```bash
git commit -s -m "Add waitlist promotion when a volunteer cancels"
```

- Write the subject in the imperative ("Add", "Fix", not "Added").
- Use the body to explain why.
- Never commit credentials, login URLs, org usernames or Ids, local paths from your computer, or `.sf/` and `.sfdx/` folders.

## Pull requests

1. Open or find an issue first for anything bigger than a small fix.
2. Fill in the pull request checklist. It mirrors the definition of done.
3. Keep it small and focused, with tests and the how-to article.
4. A reviewer approves. Portal changes also get a security review.

## Reporting bugs and asking questions

- **Bugs**: [open a bug report](../../issues/new?template=bug_report.yml). Use made-up names; never paste real volunteer data.
- **Ideas**: [open a feature request](../../issues/new?template=feature_request.yml) or start a [Discussion](../../discussions).
- **Questions**: ask in [Discussions](../../discussions).

Issues labeled `good first issue` are a good place to start.
