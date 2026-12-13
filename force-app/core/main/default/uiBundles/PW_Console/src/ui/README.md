# Portwood component library (`src/ui`)

Every Console screen is built from these components and nothing else. Import from `@/ui`.
They take their words as props (from `useI18n().t(...)`), style themselves with the
`--pw-*` CSS variables generated from `score/design/tokens.json`, and meet WCAG 2.1 AA:
labels on every control, keyboard operable, visible focus, and never color alone.

## Components

| Component                                                         | Use it for                                                                                                                                                                         |
| ----------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Button`                                                          | A button with words and an icon (both required). `variant`: `go` (blue, the one main action), `stop` (red, Stop), `plain`. `busy` + `busyLabel` while it works.                    |
| `ButtonLink`                                                      | A Console route that looks like a button (`to`, `variant`, `label`, `icon`).                                                                                                       |
| `LinkButton`                                                      | A button that looks like a link, such as Back or Change. `action` marks it for the test harnesses (the wizard uses `action="back"`).                                               |
| `TextField`, `TextAreaField`, `NumberField`                       | Text and number answers. Every field takes `name`, `label`, `hint`, `error`, `required`, `labelHidden`.                                                                            |
| `DateField`, `TimeField`                                          | Native date and time inputs (`YYYY-MM-DD`, `HH:MM`).                                                                                                                               |
| `SelectField`                                                     | A short list of choices (`options: { value, label }[]`).                                                                                                                           |
| `RadioCards`                                                      | Two to six choices shown as large cards, each with a label, optional hint, and icon. Arrow keys move between them.                                                                 |
| `CheckboxField`, `FileField`                                      | A yes/no and a file picker.                                                                                                                                                        |
| `Field`, `FieldError`, `useFieldIds`                              | The label, hint, and error wrapper the fields share, for a new field type.                                                                                                         |
| `Card`                                                            | A titled panel with an optional icon and actions.                                                                                                                                  |
| `StatTile`                                                        | A number with its label, optional detail, and a status badge (`status`, `statusLabel`).                                                                                            |
| `StatusBadge`                                                     | `tone`: `success` (green), `warning` (amber), `danger` (red), or `info` (blue), always with an icon and words.                                                                     |
| `Table`                                                           | A data table with a caption and `state`: `ready`, `loading`, or `error` (with `onRetry`). Shows `emptyMessage` and `emptyAction` when there are no rows.                           |
| `ToastProvider`, `useToast`                                       | Short messages: `useToast().show({ tone, message })`. Toasts are announced, pause on hover or focus, and have a Dismiss button.                                                    |
| `Dialog`                                                          | A modal with a title, optional description, and actions. Focus moves in, is trapped, and returns to the opener.                                                                    |
| `Steps`                                                           | A progress list (`steps`, `currentIndex`). Each item is read aloud as "When, done", "Dates, you are here", and so on.                                                              |
| `Notice`                                                          | An inline message with a tone and an icon.                                                                                                                                         |
| `Heading`, `VisuallyHidden`, `Icon`                               | A heading at a chosen level, text only screen readers hear, and the bundled icon set (`ICONS` lists the names).                                                                    |
| `PageShell`                                                       | The Console frame: skip link, header with the app and product names, menu, Help button, and the help panel.                                                                        |
| `Page`                                                            | One screen inside the shell: `title` (the page's `h1`), `intro`, `actions`, and `width` (`page` or `measure` for forms).                                                           |
| `HelpProvider`, `useHelp`, `usePageHelp`, `HelpLink`, `HelpPanel` | In-app help. `usePageHelp(slug, step?)` names the page's how-to article for the Help button; `HelpLink` opens one article step in the panel. Article links never leave Salesforce. |

## Rules

- One blue `go` button per view. Stop is red. Back is a `LinkButton`, never a button.
- Every button has words and an icon. Icon-only buttons are not allowed.
- No literal strings in JSX: ESLint rejects them. Put new words in `score/labels/<module>.yaml`.
- No colors, font names, or pixel sizes in CSS: use `var(--pw-*)`. `styles.test.ts` fails on a
  hex, `rgb()`, `hsl()`, a font family that is not a variable, `@import`, `url()`, or a
  `--pw-*` name the tokens do not define.
- Need a new component? Add it here with a test (Testing Library and the axe check in
  `src/test/axe.ts`), not in a page.

## In-app help

The docs track generates `PW_Help` (a static resource) from `docs/how-to/`. The Console runs on its
own host, where a script cannot read `/resource` files, so the help index is built into the
bundle: `npm run help:sync` writes `src/console/generated/helpIndex.ts` from
`force-app/core/main/default/staticresources/PW_Help/index.json` (the build runs it first, and a
test fails if the copy is stale). Article pictures and pages load from the org's static
resources, and org links open on the org's Lightning host in a new tab. The panel finds the
article for the screen on show from the index's `screens` map, keyed by the Console deep link
(`/app/c__PW_Console#/<route>`).
