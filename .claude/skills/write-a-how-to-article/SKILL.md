---
name: write-a-how-to-article
description: Write the how-to knowledge article every Portwood feature ships with, with a screenshot of every step taken from a scratch org and click-through links. Use when a feature is user-facing, when a screen changes, or when the docs lint fails.
---

# Write a how-to article

A feature is not done until its article is merged and the in-app help panel links to it. The writer's guide is `docs/how-to/README.md`; this is the short recipe.

## Recipe

1. **Name it.** Pick a slug: the task as the reader says it, lowercase with dashes (`plan-a-shift-schedule`). Put `article: <slug>` on the task card in `score/tasks/`.
2. **Copy the template.** `cp docs/how-to/_TEMPLATE.md docs/how-to/<slug>.md`. Fill in the front matter: `slug`, `title` (starts with a verb), `audience`, `module`, `cards`, `prerequisites`, `next` (a slug or `index`), and `deep_links` (every org path a step opens).
3. **Write the steps.** One `### Step N: Title` each, with:
    - one sentence that says what to do (extra detail goes in a `> Tip:` line);
    - a code block only if the reader types a command;
    - `![Step N: what the screen shows](images/<slug>/step-NN.png)`;
    - `**Open this screen:** [Screen name]({{org}}/app/c__PW_Console#/<route>)` for Console screens (never `/lightning/n/PW_Console`, which does not open the app), `{{org}}/lightning/...` for other org screens, `{{site}}/#/<route>` for portal pages, `{{repo}}/...` for repo files.
    Plain words, grade 6 or lower. Name buttons as the screen does, in bold.
4. **Write the capture file.** `tests/journeys/docs/<slug>.docs.ts`, titled with `@article:<slug>`:

    ```ts
    import { test } from '../lib/fixtures';
    import { captureStep } from '../lib/capture';

    test('plan a shift schedule @article:plan-a-shift-schedule', async ({ page, org }) => {
        await org.open('{{org}}/app/c__PW_Console#/shifts/new');
        await captureStep(page, 'plan-a-shift-schedule', 1, { highlight: page.getByRole('button', { name: 'Next' }) });
    });
    ```

    Use the same deep links as the article. `captureStep` hides dates, times, Ids, usernames, and emails; use `mask` for live numbers and `highlight` for what to click. Use `captureTerminal` for command-line steps. Use sample data only. Pictures never show the Salesforce header or app bar; when a step's action happens there (search, the App Launcher), capture the result of the step and say in the alt text what the reader sees then.
5. **Take the pictures.** `npm run docs:screenshots -- --org <your scratch org alias> --article <slug>`. Look at every picture. Never edit one by hand.
6. **Lint.** `npm run docs:lint` must pass: front matter, a screenshot file and a link on every step, a working next link, and grade 6 or lower.
7. **Build the in-app help.** `npm run generate` (runs `tools/generators/help/index.ts`). Commit the article, the pictures, and the generated `PW_Help*` static resources together.
8. **Link it from the screen.** The Console help panel finds the article through `PW_Help/index.json`; make sure the screen's route matches a `deep_links` entry (see the `build-a-console-screen` skill).
9. **Commit** with `git commit -s`.
