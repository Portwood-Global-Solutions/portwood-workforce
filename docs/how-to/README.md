# How-to articles

Every Portwood feature has a how-to article here. Each one walks through a task step by step, with a picture of every step and a link that opens that exact screen in your org.

The same articles ship inside Portwood as in-app help. They also publish to the docs site.

## For writers

Every feature ships with its article. A feature is not done until its article is merged and the in-app help panel links to it.

### The shape of an article

Copy [`_TEMPLATE.md`](_TEMPLATE.md) to `<slug>.md`. The slug is the file name: lowercase words joined by dashes, such as `plan-a-shift-schedule`.

1. **Front matter** at the top: `slug`, `title`, `audience`, `module`, `cards` (task card IDs), `prerequisites`, `next`, and `deep_links` (every org screen a step opens).
2. **Why you'd do this**: what the reader gets, in one or two sentences.
3. **Before you start**: permission set groups, settings, and articles to read first.
4. **Steps**: one `### Step N: Title` per step. Each step has, in this order:
    - one sentence that says what to do;
    - a code block, only if the reader types a command;
    - an optional `> Tip:` line for anything extra;
    - a screenshot: `![Step N: what the screen shows](images/<slug>/step-NN.png)`;
    - a click-through link: `**Open this screen:** [Screen name]({{org}}/lightning/...)`.
5. **What's next**: a link to the next article (or to this list).

### Writing rules

- Write for a part-time coordinator who has never used Salesforce. Plain words, grade 6 or lower.
- Short sentences. Say "you". One idea per sentence.
- Name buttons and fields exactly as the screen shows them, in **bold**.
- Call things by what they do, not by Salesforce terms: "the shift", not "the PW_Shift\_\_c record".
- Alt text starts with `Step N:` and says what the picture shows, so a screen reader user gets the same help.
- Never show a real person, email address, username, or record Id. The capture tool hides dates, Ids, usernames, and emails; use sample data for everything else.

### Links

| Link starts with | Opens | Use it for |
| --- | --- | --- |
| `{{org}}/` | That screen in the reader's own org. In-app help turns it into a link in the same org. | Every step that happens in Salesforce or the Console. Console screens look like `{{org}}/app/c__PW_Console#/shifts/new`. |
| `{{site}}/` | A page on the org's volunteer portal site. In-app help opens it in a new tab. | Steps a volunteer takes in the portal. |
| `{{repo}}` | A file in the Portwood code on GitHub. | Steps for contributors, such as editing a config file. |
| `https://` | An outside page. In-app help opens it in a new tab. | Only when there is no screen in the org to open. |
| `<slug>.md` | Another article. | Prerequisites and What's next. |

### Screenshots

Never take or edit screenshots by hand. Each article has a capture file, `tests/journeys/docs/<slug>.docs.ts`, that walks the steps in a scratch org and calls `captureStep(page, '<slug>', N)` for each one. `captureStep` saves `images/<slug>/step-NN.png` at double resolution, hides dates, times, record Ids, usernames, and emails, and can outline the thing to click (`highlight`) or cover live numbers (`mask`). Steps done at a command line use `captureTerminal`.

```bash
npm run docs:screenshots -- --org <alias> --article <slug>   # retake one article
npm run docs:screenshots -- --org <alias>                    # retake them all
npm run docs:lint                                            # check every article
npm run generate                                             # rebuild the in-app help
```

The capture run logs in with a fresh one-time URL from the Salesforce CLI each time and never saves it. The nightly journey runs retake every picture, so they never go stale.

### What the lint checks

`npm run docs:lint` (`tools/docs/lint-articles.ts`) fails when an article:

- has no front matter, or a field is missing or wrong;
- has a step out of order, with more than one sentence of instruction, with no screenshot, or whose screenshot file is missing;
- has a step with no click-through link, or opens an org screen not listed in `deep_links`;
- names a next article or prerequisite that does not exist;
- has a picture in `images/<slug>/` that no step uses;
- reads above grade 6 (Flesch-Kincaid, worked out offline on the prose, not the code).

It also fails when a user-facing task card in `score/tasks/*.yaml` (one with `user_facing: true` or `screens`) has no `article: <slug>`.

### In-app help

`npm run generate` runs `tools/generators/help/index.ts`. It turns each article into a zip static resource, `PW_Help_<slug>` (the page and its pictures), and writes `PW_Help/index.json`. The Console help panel reads that index: each article's title and steps, plus a `screens` map from each org path to the article steps that open it, so the panel can show help for the screen the user is on. The help pages load nothing from outside the org. Never edit the generated files; CI runs the generator with `--check` and fails on any difference.

## All articles

<!-- GENERATED:index start. Built by tools/generators/help/index.ts; do not edit between these lines. -->

| Article | For | Module | Steps |
| --- | --- | --- | --- |
| [Add members from a group record](add-members-from-a-group-record.md) | coordinator | groups | 4 |
| [Add several members to a group](add-several-members-to-a-group.md) | coordinator | groups | 3 |
| [Answer volunteer replies](answer-volunteer-replies.md) | coordinator | messaging | 3 |
| [Approve a payout batch](approve-a-payout-batch.md) | coordinator | provider-slots | 3 |
| [Approve swaps and find cover](approve-swaps-and-find-cover.md) | coordinator | swaps | 3 |
| [Build a training course](build-a-training-course.md) | coordinator | training | 4 |
| [Change Portwood settings](change-portwood-settings.md) | admin | setup | 3 |
| [Check people in at an event](check-people-in-at-an-event.md) | coordinator | events | 3 |
| [Check people in on the day](check-people-in-on-the-day.md) | coordinator | hours | 7 |
| [Check uploaded credentials](check-uploaded-credentials.md) | coordinator | training | 2 |
| [Choose what impact to count](choose-what-impact-to-count.md) | admin | impact | 4 |
| [Connect a background check or payment provider](connect-a-background-check-or-payment-provider.md) | admin | provider-slots | 7 |
| [Create a waiver](create-a-waiver.md) | coordinator | waivers | 4 |
| [Create an event](create-an-event.md) | coordinator | events | 7 |
| [Fill a shift](fill-a-shift.md) | coordinator | assignment | 4 |
| [Find your way around the Console](find-your-way-around-the-console.md) | coordinator | console | 3 |
| [Import volunteers from a spreadsheet](import-volunteers-from-a-spreadsheet.md) | admin | import | 6 |
| [Log hours for your ongoing role](log-hours-for-your-ongoing-role.md) | volunteer | placements | 3 |
| [Make an impact report for funders](make-an-impact-report-for-funders.md) | coordinator | impact | 3 |
| [Manage groups and families](manage-groups-and-families.md) | coordinator | groups | 5 |
| [Manage shifts on the Calendar](manage-shifts-on-the-calendar.md) | coordinator | scheduling | 5 |
| [Move from Volunteers for Salesforce](move-from-volunteers-for-salesforce.md) | admin | import | 3 |
| [Make a shift schedule (practice run)](new-shift-schedule.md) | coordinator | console | 10 |
| [Open a shift from an email](open-a-shift-from-an-email.md) | volunteer | assignment | 2 |
| [Pay stipends and expenses](pay-stipends-and-expenses.md) | admin | provider-slots | 5 |
| [Place someone in an ongoing role](place-someone-in-an-ongoing-role.md) | coordinator | placements | 9 |
| [Plan a company team day](plan-a-company-team-day.md) | coordinator | groups | 6 |
| [Plan a recurring schedule](plan-a-recurring-schedule.md) | coordinator | scheduling | 4 |
| [See a person's schedule in the Console](see-a-person-schedule-in-the-console.md) | coordinator | assignment | 2 |
| [See who signed a waiver](see-who-signed-a-waiver.md) | coordinator | waivers | 3 |
| [Set up a Portwood Workforce development org](set-up-a-development-org.md) | contributor | platform | 9 |
| [Set up chapters](set-up-chapters.md) | admin | chapters | 7 |
| [Set up Portwood](set-up-portwood.md) | admin | setup | 7 |
| [Sign a background check form](sign-a-background-check-form.md) | volunteer | waiver | 3 |
| [Sign a waiver](sign-a-waiver.md) | volunteer | waiver | 4 |
| [Sign up for a shift](sign-up-for-a-shift.md) | volunteer | assignment | 4 |
| [Start a new program](start-a-new-program.md) | coordinator | scheduling | 4 |
| [Start your day on the Console Home page](start-your-day-on-the-console-home-page.md) | coordinator | insights | 4 |
| [Take members out of a group](take-members-out-of-a-group.md) | coordinator | groups | 3 |
| [Update your profile](update-your-profile.md) | volunteer | portal-identity | 7 |

<!-- GENERATED:index end -->
