# Movement 1 task cards

Each card is one small, testable slice of Portwood Workforce: one service part, one Console screen, one portal page, one record-page component or flow, or one set of reports. A builder agent gets one card, changes only the files the card lists, and is done when the card's tests, regression scripts, and how-to article pass.

One file per module holds that module's cards. `docs/build/task-board.md` is generated from them: cards per module, the delivery slices, and the dependency waves.

```bash
node tools/generators/contracts/validate.ts       # check the contracts and every card
node tools/generators/contracts/index.ts          # regenerate code and the task board
node tools/generators/contracts/index.ts --check  # fail if anything generated is out of date
```

## A card file

```yaml
module: HRS                    # the module prefix; matches the contract's module
service: Hours                 # the contract the module builds, when there is one
cards:
  - id: HRS-005                # module prefix, dash, three digits
    status: todo               # todo (the default), doing, or done; a done card's regression specs hold no fixme
    slice: first               # optional: a delivery slice that runs ahead of its wave (see Delivery slices)
    priority: 2                # with slice: the card's merge round in the slice, 1 first
    title: Approve hours       # for user-facing cards, the article title: a task that starts with a verb
    section: screen            # service | screen | portal | lwc | report | data | platform | catchup
    effort: high               # the agent effort (CLAUDE.md, "Models and effort")
    user_facing: true          # true for anything a person sees; the docs lint needs an article
    screens: [hours-approval]  # screen keys (score/screens/<key>.yaml, src/screens/<key>/)
    goal: The hours approval queue ...
    score_slices:              # the parts of the score to read first; # points inside a file
      - score/contracts/hours.yaml#decideHours
    implements: []             # Service.operation keys this card builds (service and data cards)
    consumes:                  # Service.operation keys it calls
      - Hours.listHoursForApproval
      - Hours.decideHours
    files:                     # the only paths it may change; a path ending in / owns the folder
      - force-app/core/main/default/uiBundles/PW_Console/src/screens/hours-approval/
      - score/screens/hours-approval.yaml
      - score/labels/hours-approval.yaml
      - docs/how-to/approve-hours.md
      - docs/how-to/images/approve-hours/
    test_files:                # tests, written first by the test writer; also owned by this card
      - force-app/core/main/default/uiBundles/PW_Console/src/screens/hours-approval/HoursApprovalScreen.test.tsx
      - tests/regression/ui/hrs/HRS-005.spec.ts
      - tests/regression/api/hrs/HRS-005.spec.ts
      - tests/journeys/docs/approve-hours.docs.ts
    read_only:                 # inputs it uses but never changes
      - force-app/core/main/default/uiBundles/PW_Console/src/api/generated/
    depends_on: [CON-001]      # cards that must merge first
    acceptance:
      feature: score/acceptance/hrs.feature
      scenarios:               # scenario names in that feature file
        - A coordinator approves ten entries at once
    test_plan:
      unit: [...]              # what the unit tests prove
      bulk: [...]              # 200-record cases (required on service and data cards)
      negative: [...]          # errors, permissions, accessibility
      guest: [...]             # session and scope cases (required when portal or public operations are involved)
      blue_button: [...]       # for a wizard: required answers only, blue button only, reaches the end
      regression:              # standing rule 13; both tagged @card:HRS-005
        ui: tests/regression/ui/hrs/HRS-005.spec.ts
        api: tests/regression/api/hrs/HRS-005.spec.ts
    article:                   # the how-to article outline (docs/how-to/_TEMPLATE.md)
      slug: approve-hours
      title: Approve hours
      audience: coordinator    # coordinator | lead | admin | volunteer | group-leader | contributor
      module: hours
      prerequisites: []
      next: log-hours-for-someone   # another slug, or index
      steps:
        - do: Open Approve Hours from the Console menu.
          screen: The Approve Hours list        # what the step's screenshot shows
          link: "{{org}}/app/c__PW_Console#/hours/approve"
    budget:
      ci_attempts: 3           # build rule 12
      changed_lines: 400       # build rule 6
```

## Sections

| Section | What the card builds | Where its files live |
| --- | --- | --- |
| `service` | One part of a service contract: `PW_<Service><Part>Service`, its selector, its `System` class when portal or public operations are in it, and the Flow actions, jobs, and REST resources the contract names for those operations | `force-app/core/<folder>/classes/` |
| `data` | A service part that is mainly a nightly job over data (the metric snapshot job, the retention purge) | `force-app/core/<folder>/classes/` |
| `screen` | One Console screen or wizard, on the generated mocks | `PW_Console/src/screens/<key>/` |
| `portal` | One portal page, on the generated mocks | `PW_Portal/src/screens/<key>/` |
| `lwc` | One record-page component, quick action, or screen flow | `force-app/core/main/default/lwc/<name>/`, `flows/` |
| `report` | Report types, a report folder, and a dashboard | `reportTypes/`, `reports/`, `dashboards/` |
| `platform` | A change to shared platform code that no contract operation describes (the identity resolver, the wizard engine); it implements no operation and names at least one regression script | `force-app/core/main/default/classes/`, `PW_Console/src/wizard/` |
| `catchup` | The work the Movement 1 fast lane deferred for the cards it `covers`: tests written apart from the code, regression scripts, articles, and the red team pass (see Fast lane catch-up) | the files of the cards it covers |

Screen and portal cards each own their own strings file, `score/labels/<screen key>.yaml`, and screen definition, `score/screens/<screen key>.yaml`, so two cards never edit one file. Label keys stay globally unique in the `module.area.name` form (`hours.approval.title`); the file name only groups them.

`CON-001` and `POR-001` build the Console and portal shells: each screen folder brings its own `route.tsx`, and the shell finds it, so no two screen cards touch the same route table or menu file.

## Delivery slices

Waves say when a card may start. A delivery slice says which cards go first, so that one flow works
end to end in the preview org before the rest of the board. A slice card carries `slice` (a name from
`SLICE_PLANS` in `tools/generators/contracts/lib/tasks.ts`, which also names the build doc that plans
it) and `priority`, its merge round. Only `first` exists today: `docs/build/m1-first-slice.md`.

A slice card **starts** after its `depends_on` cards merge, like any card. It **merges** only after
those cards and the cards that implement each operation it `consumes` (the board's "Merges after"
column), so an org deployed from main never answers a screen with "not built yet". Builders still work
on the generated mocks and stubs until then.

## Fast lane catch-up

While the Movement 1 fast lane runs (`docs/build/m1-first-slice.md`, "Fast lane";
`docs/build/org-checks.md`), a card merges on its own Apex tests, Vitest, and the scan, and some of its
work waits: tests written apart from the code by a separate test writer, its regression scripts, its
how-to article, and a red team pass over its guest and public paths. So nothing is lost, each module
has one catch-up card (`section: catchup`) that lists every card of the module it `covers`, with one
`test_plan.unit` line per covered card naming what is owed. A catch-up card implements nothing,
depends on every card it covers, needs no scenarios or regression script of its own, and may change
the files the covered cards own. `CON-005` restores the full rules (`--full` by default for every
merge) once every catch-up card is done.

```yaml
  - id: SHF-008
    section: catchup
    covers: [SHF-001, SHF-002]
    depends_on: [SHF-001, SHF-002]
    files: []
    test_plan:
      unit:
        - 'SHF-001: tests written apart from the code (...); regression scripts ... pass every scenario, with no fixme'
```

## Follow-up cards

A follow-up card changes files that an earlier card owns, after that card merges: a step added to a
wizard, or a box added to a screen, once the service it needs exists. It names the earlier card in
`follows` and lists it in `depends_on`, so the two never change the files at the same time; it lists
the files it changes in its own `files`. A change to those files runs the regression scripts of both
cards.

```yaml
  - id: SHF-010
    follows: [SHF-004]
    depends_on: [SHF-004, SHF-009]
    files:
      - force-app/core/main/default/uiBundles/PW_Console/src/screens/program-wizard/
```

## Movement 0 example cards

`CON-000` (`con.yaml`) and `PLAT-000` (`platform.yaml`) register features that already work so the
regression harness has a real UI flow and a real API script to run (`tests/regression/README.md`).
They carry `example: true` and the number `000`, which only example cards use. An example card builds
no operation and depends on no card, needs no article, needs at least one of `regression.ui` and
`regression.api` rather than both, and takes its folder for those scripts and its feature file from
its card file's name (`platform.yaml` uses `tests/regression/api/platform/` and
`score/acceptance/platform.feature`). The task board leaves them out.

## Rules the validator enforces

- **Ids**: `<MODULE>-NNN`, the prefix equal to the card's module, unique across every file. `000` is
  kept for example cards.
- **Status**: `todo`, `doing`, or `done`. `node tools/generators/regression/index.ts --check` fails when
  a done card's regression specs still hold a `test.fixme` or `test.skip`.
- **Contracts**: every `implements` and `consumes` key is a real operation; every operation in `score/contracts` is implemented by exactly one card; only service and data cards implement; Console screens and LWCs consume staff operations; portal pages consume portal and public operations.
- **One owner per file**: no path in `files` or `test_files` is owned by two cards that are not done (a card that is not done may take over a path of a `done` card, whose regression scripts still run when that path changes; a catch-up card may change the files of the cards it covers, and a follow-up card the files of the cards it `follows`) (a folder owns everything under it; a `.cls` also owns its `-meta.xml`). No card owns generator output (`force-app/*/contracts/`, `src/api/generated/`, `src/api/mocks/`, the task board, the contracts, or these cards). Every path is repo-relative.
- **Dependencies**: every `depends_on` names a card, and the graph has no cycle. Screens and portal pages wait only for their shell; they build on mocks. Service cards and LWCs wait for the service parts they call.
- **Catch-up**: a catch-up card covers cards of any section but `catchup`, depends on each, and
  implements nothing. While any catch-up card exists, every card that is not `done` is covered by
  exactly one. A catch-up card's `changed_lines` may be up to 400 for each card it covers.
- **Follow-ups**: each card in `follows` is a task card other than a catch-up card, and is also in
  `depends_on`. A catch-up card follows none. A follow-up service card may implement no operation: it
  changes the operations of the card it follows.
- **Slices**: `slice` is a known slice name and needs a whole-number `priority` from 1; `priority` needs `slice`. Every card a slice card merges after is `done`, or is in the same slice with a lower priority.
- **Acceptance**: the feature is `score/acceptance/<module>.feature`, with at least one scenario; scenario names are unique within a feature.
- **Test plan**: unit and negative cases on every card; 200-record bulk cases on service and data cards; guest cases wherever portal or public operations are involved.
- **Regression scripts** (standing rule 13): every card names `regression.api` at `tests/regression/api/<module>/<ID>.spec.ts`; screen, portal, LWC, and report cards also name `regression.ui` at `tests/regression/ui/<module>/<ID>.spec.ts`. Both are in `test_files`, are written before the code, and carry the tag `@card:<ID>`. The UI script also takes the article's screenshots.
- **Articles** (standing rule 12): a screen, portal, LWC, or report card is user-facing (`user_facing: true` or `screens`). A user-facing card has an article outline with a valid, unique slug, an audience from the list above, and steps that each say what to do, what the screenshot shows, and a link starting with `{{org}}/` (the org's Lightning host) or `{{site}}/` (the portal site). `next` is `index` or another article. The card owns `docs/how-to/<slug>.md`, its `images/<slug>/` folder, and the capture file `tests/journeys/docs/<slug>.docs.ts` (docs/how-to/README.md, Screenshots).
- **Budget**: `ci_attempts` is 3 and `changed_lines` is at most 400.

## Deep links

- Console screens: `{{org}}/app/c__PW_Console#/<route>` (the Console's hash routes, as in docs/how-to/README.md).
- Portal pages: `{{site}}/#/<route>`, where `{{site}}` is the portal site address including its `volunteer` path.
- Record-page components: the object's list view, `{{org}}/lightning/o/<Object>/list`, then a record.
- Reports and dashboards: `{{org}}/lightning/o/Report/home` and `{{org}}/lightning/o/Dashboard/home`.
