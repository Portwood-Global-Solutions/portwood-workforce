# Org checks: run them locally

Portwood Workforce splits its checks in two.

| Checks | Where they run | Who runs them |
| --- | --- | --- |
| **Static**: Prettier, ESLint, TypeScript, every generator in `--check` mode, contracts, acceptance scenarios, docs lint, the tool tests, Vitest and the build of each UI bundle, and the full Code Analyzer scan | GitHub CI, on every pull request and in the merge queue (`.github/workflows/checks.yml`) | GitHub |
| **Org-backed**: deploy to a fresh scratch org, every local Apex test with the coverage gate, the guest security suite, and the regression scripts | `npm run ci:local` (`scripts/ci-local.sh`) on the maintainer's machine | The maintainer, before merging |

## Why org checks run locally

The Dev Hub is the maintainer's production org. No standing sign-in to it exists anywhere but the maintainer's own machine: no GitHub secrets, no GitHub environment, and no integration user. GitHub CI never signs in to a Salesforce org. So the maintainer's local run is the judge for the org-backed checks, and GitHub CI is the judge for the static checks.

## Run the org gate

You need the Salesforce CLI signed in to the Dev Hub on your machine (`sf org login web --set-default-dev-hub`, once), and Node 22.18 or later.

```bash
npm run ci:local                       # the gate: fresh scratch org, touched cards' regression scripts
npm run ci:local -- --full             # fresh scratch org, every Apex class gated, the full regression suite
npm run ci:local -- --keep             # keep the scratch org afterwards, to look around or re-run
npm run ci:local -- --org <alias>      # re-run against an org you already have (not the gate)
npm run ci:local -- --base <ref>       # compare with <ref> (default: origin/main, else main)
npm run ci:local -- --dev-hub <alias>  # lease from this Dev Hub (default: $PW_DEV_HUB, else the CLI default)
npm run ci:local -- --fast --org <alias> [--card <ID>]   # Movement 1 fast lane: one card, against a shared org
```

The run:

1. runs every static check GitHub CI runs, including the Code Analyzer scan;
2. leases a fresh scratch org from `config/project-scratch-def.json` for one day (`npm run pool:lease`, which refuses when the Dev Hub is low on scratch orgs);
3. deploys every package;
4. runs every local Apex test with the coverage gate (`scripts/ci/apex-tests.ts`): 90% on each class changed since the base ref, or on every class with `--full`; a class with no lines to cover passes;
5. runs the guest security suite when guest-facing code changed (always with `--full`);
6. runs the regression scripts of the task cards the change touches (`scripts/ci/changed-cards.ts`), or the whole suite with `--full`, after loading the sample data;
7. deletes the scratch org unless you add `--keep`.

Every step runs, and the summary lists what failed. The run prints no session, login address, or org Id.

## Before merging

- While the Movement 1 fast lane runs, follow "The Movement 1 fast lane" and "Merge rounds and the full suite" below instead.
- Run `npm run ci:local` on the pull request's branch, and tick **Ran `npm run ci:local` on a fresh scratch org: passed** in the pull request.
- For a release, a change to the platform frameworks, or a merge of several branches, run `npm run ci:local -- --full`.
- GitHub's required check is the static job, `checks / Format, lint, generators, docs, Code Analyzer`, on the pull request and in the merge queue.

## The Movement 1 fast lane

The maintainer approved a fast lane for Movement 1: it lasts until the app works end to end (every
golden journey clickable in the preview org), and then the full rules come back. Card `CON-004` ends it.

**Each card, before it asks to merge**, runs:

```bash
npm run ci:local -- --fast --org pwv-preview --card <ID>
```

That run does the quick static checks (Prettier, ESLint, TypeScript, generators, contracts,
acceptance), Vitest and the build of a UI bundle the change touches, and the Code Analyzer scan at
zero. Then it takes the deploy lock on the org, deploys only the metadata the change touched since the
base ref, runs the touched cards' own Apex test classes there, runs the guest security suite when
guest-facing code changed, and lets the lock go. It leases no scratch org, applies no coverage gate,
and runs no regression scripts.

The **deploy lock** is a folder in the clone's shared git directory, one per org, so every worktree on
the machine waits its turn; `--lock-wait <minutes>` sets how long (60 by default). The run that holds it
writes its branch and cards into it. If a run was killed and left the lock behind, the waiting run
prints the folder to remove. A change that deletes files, or the sync after a merge round, uses
`--deploy-all`.

**Deferred** while the fast lane runs, and owed by each module's catch-up card (`section: catchup` in
`score/tasks/<module>.yaml`): tests written apart from the code by a separate test writer, the
regression scripts, the how-to articles with their screenshots, the red team pass for cards with guest
or public paths, and the full suite on every merge.

## Merge rounds and the full suite

Cards merge in **rounds**: each round is an integration branch with the cards whose fast lane passed and
whose dependencies and services have merged (merge after services: a screen merges after the cards that
build the operations it calls). Each round runs the full suite once:

```bash
git switch -c round/<n> origin/main
git merge --no-ff <card branch> ...        # each card branch of the round
npm run ci:local -- --full                 # fresh scratch org, every check, all Apex, the whole suite
```

If the round passes, it merges to main, and pwv-preview is synced with main under the lock
(`npm run ci:local -- --fast --org pwv-preview --deploy-all`). A `--full` run also runs before any gate.

**If a round fails, bisect it** to find the card:

1. Split the round's card branches into two halves. Make `round/<n>a` from `origin/main` with the first
   half and run `npm run ci:local -- --full` on it.
2. If it fails, the card is in that half: split it again. If it passes, the card is in the other half:
   test `round/<n>b`, with the first half merged in, the same way.
3. Stop when one card's branch turns a passing branch red. Drop that card from the round, send it back
   to its builder with the failing check, and merge the rest.

A round of 8 cards needs at most three more runs. Keep rounds small enough (8 to 10 cards) that a
bisect costs less than an hour of the org gate.

## If cloud CI is wanted later

Cloud CI would need a JWT sign-in for an integration user, through a **classic connected app**. This Dev Hub cannot create new connected apps, so that path is closed today. It would also need the secrets kept in a GitHub environment that only `main` and the merge queue may use, never on pull requests, because the repository is public. Packaging (`sf package version create`) would need the CreatePackaging permission, which needs near-admin rights, so the nightly rehearsal's package builds need their own owner either way.
