# Portwood design standard

Every Console screen and portal page follows this page. It builds on the tokens in
`score/design/tokens.json` (CSS variables `--pw-*`), the components in `PW_Console/src/ui`, and
the wizard engine in `PW_Console/src/wizard`. The look described here is the default theme for
both the Console and the portal; no screen turns it on for itself.

The audit that measured every screen against this page is [audit.md](audit.md). Today, Home, and
Calendar are the reference screens: when in doubt, copy them. A screen card is done only when it
meets the [definition of done](#definition-of-done-for-screen-cards) at the end of this page.

**The test for every screen:** a part-time coordinator who has never used Salesforce opens it
cold. Within five seconds they can say what the screen is for and what to press first.

---

## 1. Layout grid and page widths

| Rule | Value | Token |
| --- | --- | --- |
| Content column, list and dashboard pages | max 1280px | `--pw-size-page` (80rem) |
| Content column, wizards and forms | max 640px | `--pw-size-measure` (40rem) |
| Page gutter, 768px wide and up | 24px each side | `--pw-space-6` |
| Page gutter, under 768px | 16px each side | `--pw-space-4` |
| Top of page to the title | 40px (24px under 768px) | `--pw-space-10` |
| Columns | 12, 24px gaps (`--pw-space-6`); cards are 4, 6, or 12 columns wide | |
| Help panel | 384px, beside the page; the page narrows, it never scrolls sideways | `--pw-size-panel` |

Breakpoints (CSS custom properties can't drive media queries, so use the numbers):
**480px** (small phone), **640px** (phone: tables stack, page actions drop below the intro),
**768px** (tabs fold into Menu), **1280px** (desktop).

- **One left edge.** The page title, the intro, the toolbar, cards, tables, and the wizard card
  all start at the same x position. `.pw-page` (and the portal's `#pw-main > *`) is centered
  at most 1280px wide with the same gutters on every page; a wizard is narrower
  (`Page measure`), but it is left-aligned under its title, not centered. *Don't:* a screen
  that adds its own `max-width`, `margin`, or padding around the page.
- **Never scroll sideways at 390px or wider.** Nothing in the shell or a page may be wider than
  the window. Tables follow section 7 on phones.
- **The shell header is one row.** It holds the product mark, one row of tabs, and Help. The
  Console tabs are Home plus the sections (Shifts, Events, People, Hours, Messages, Setup),
  each with its icon; the active tab has a blue line under it. A section with more than one
  page shows its pages as a row of pills under the header (the subnav, labeled
  "<Section> pages"). The tab row and the subnav scroll inside themselves, never the page.
  `PageShell` takes `ShellNavEntry[]` (links and `ShellNavGroup`s); the Console builds them
  from `MENU_SECTION_ICONS` and each screen's menu section.
- **Under 768px** the tabs fold into a **Menu** button that opens the phone menu: every page,
  grouped by section, one per line. It closes when you pick a page. Menu and Help keep their
  words on the smallest phones; only their padding shrinks.
- **One active menu item.** `/programs/new` lights up Start a new program, not Programs *and*
  Start a new program (subnav links match their path exactly).
- **The portal uses the same header**: brand, tabs with the blue line on wide screens, a Menu
  list on phones. The **Sign in** link shows only when the build has a sign-in page.

## 2. Spacing scale

Use only the token steps. Base unit 4px.

| Token | px | Use it for |
| --- | --- | --- |
| `--pw-space-1` | 4 | Icon to its badge text; never between controls |
| `--pw-space-2` | 8 | Icon to button text; between buttons in a row; label to its field |
| `--pw-space-3` | 12 | Table cell padding (vertical); between a field and its hint |
| `--pw-space-4` | 16 | Between fields in a toolbar; table cell padding (horizontal); card padding on phones |
| `--pw-space-6` | 24 | Between fields in a form; card padding; title block to content; page gutter |
| `--pw-space-8` | 32 | Between sections and between cards stacked on a page |
| `--pw-space-12` | 48 | Above a page-level empty state |
| `--pw-space-16` | 64 | Bottom of the page |

- A page is a vertical stack with a 24px gap. A section break is 32px.
- **Empty things take no room.** A live region (`role="status"`, `role="alert"`) that has no
  message must not add a gap. *Don't:* the 112px hole between the pickers and the table on
  Today, made by two empty live regions in a 24px-gap stack.
- No `margin` tweaks inside screens to fix alignment; fix the component.

## 3. Type scale

System font stack only (`--pw-font-family-sans`); no web fonts.

| Role | Size / weight / line height | Token | One per… |
| --- | --- | --- | --- |
| Page title (`h1`) | 30 / 700 / 1.25 | `--pw-type-page-title-*` | page |
| Wizard question (`h2`) | 24 / 700 / 1.25 | `--pw-type-question-*` | step |
| Section and card title, table caption (`h2`) | 20 / 600 / 1.375 | `--pw-type-section-title-*` | section |
| Page intro | 18 / 400 / 1.5, muted | `--pw-font-size-lg`, `--pw-color-text-muted` | page |
| Body, table cells, field values | 16 / 400 / 1.5 | `--pw-type-body-*` | |
| Field label | 16 / 600 / 1.375 | `--pw-type-label-*` | |
| Hint, caption, meta (time under a date) | 14 / 400 / 1.5, muted | `--pw-type-caption-*` | |
| Big number in a stat tile | 36 / 700 / 1.25 | `--pw-type-stat-*` | |

- Headings go in order: one `h1`, then `h2` for each card, table, or step.
- Sentence case everywhere. No all caps except the 12px product word in the header.
- *Don't:* a 20px bold "Shifts you can take" `h2` directly under a 30px `h1` with no intro
  between (portal Swap a shift); add the intro or drop the `h2`.

### The page header

Every page opens the same way (`Page`):

1. **Icon tile** (`icon`): a 48px blue square with the screen's icon, beside the title. Hidden
   under 640px.
2. **Eyebrow** (`eyebrow`): one short line above the title in the link color, 14px semibold:
   the date on Today and Home, the section name elsewhere ("Shifts").
3. **Title** (`h1`) and the **intro** (one line, muted, at most 640px wide).
4. **Page actions** on the right: at most one blue button.
5. **How it works** (`HowItWorks`, optional): a light-blue band with the page's 2 to 4 steps,
   numbered. Use it on pages people open every day (Today, Home, Calendar). The steps match
   the page's help article.

### Stat tiles

Counts at the top of a page (`.pw-stats`, `.pw-stat`) are white tiles with a 4px colored left
edge and a soft shadow: the number at 30 to 36px bold, the label above it in muted 14px. The
edge color carries meaning (blue expected, green here, grey done, red missed), and the label
always says it in words too.

## 4. Alignment rules

- **Toolbars** (filters and sort above a table) are one row: `align-items: end`, 16px gaps,
  so every control's bottom edge lines up and labels sit above. Helper text ("1 swap is
  waiting") goes in the table caption, not loose in the toolbar. Checkboxes in a toolbar get
  a label above like any field, or move into the table header.
- **Page header:** title and intro on the left; the page's actions on the right, bottom-aligned
  with the intro. Under 640px the actions drop below the intro, full width.
- **Tables:** text columns left; numbers, hours, and counts right; status badges left in a
  column sized to its longest badge; row actions right-aligned in the last column.
- **Wizard footer:** Back link on the left; Stop and the blue button on the right; the
  "Stop saves a draft" line under Stop, right-aligned.
- Native checkboxes are 24px (`--pw-size-icon-lg`) everywhere. *Don't:* the 13px browser
  default in Calendar and Shift roster next to 24px ones in Swaps.

## 5. Button hierarchy

| Kind | Look | Use | How many |
| --- | --- | --- | --- |
| **Go** (`variant="go"`) | Solid blue `--pw-color-action-primary-bg` | The one thing this view is for: New program, Next, Publish, Close out shift | **One per view.** A dialog is its own view. |
| **Plain** (`variant="plain"`) | White, grey edge | Everything else, including every button in a table row | Any |
| **Stop** (`variant="stop"`) | Solid red | Only the wizard's Stop (save a draft and leave) | One, in wizards |
| **Danger confirm** | Red, inside a confirm dialog only | Cancel shifts, delete | One, in the dialog |
| **Link** (`LinkButton`) | Underlined blue text | Back, Change, Open | Any |
| **Selected** | `--pw-color-action-selected-bg` with a blue edge | The chosen tab or toggle (Upcoming / Past) | Not a Go button |
| **Disabled** | Grey fill `--pw-color-action-disabled-*`, dashed edge, not-allowed cursor | Any button that can't be pressed yet | Never looks like Go or Plain |

- Every button has words and an icon (standing rule). Visible words are 1 to 3 words:
  **Check in**, not "Check in Sample contact name". Put the row's name in `aria-label`
  (`aria-label="Check in Carmen Zhou"`); it must start with the visible words (WCAG 2.5.3).
- *Don't:* Home's 14 solid blue task buttons; Today's blue Check in in every row next to the
  blue Close out shift; a blue Upcoming toggle.
- A bulk action (Approve the picked ones) is disabled until something is picked, and says
  the count: **Approve 3**.
- A disabled button says why nearby (a hint or the count), and never relies on fading alone:
  the grey fill and dashed edge pass contrast (`action.disabled` pair in `tokens.json`).
- The portal's blue button is the same blue as the Console. Branding may change the header and
  the accent line, never Go or Stop (`tokens.json` `portal.$description`).
- Sort buttons show the direction with the **up** or **down** icon *and* words.

## 6. Forms and wizard step layout

A single-screen form of fewer than 5 fields is a form, not a wizard: it keeps one blue button,
plain words, and errors on the field, but has no steps, Stop, or review.

A wizard step, top to bottom, inside one card 640px wide:

1. **Step bar**: "Step 2 of 8" then the step names. With more than 6 steps, or under 1024px,
   show only "Step 2 of 8: Role" and a thin progress bar. *Don't:* the 8-step bar wrapping
   "Check" onto a second line.
2. **Question** (`h2`, 24px) asking one thing in plain words: "Which program are these shifts for?"
3. **Hint** (16px muted, one line, says why or what happens next).
4. **The field(s).** The question is the label: hide the field label visually
   (`labelHidden`) unless the step has two or more fields. Do the same on every wizard.
   *Don't:* New program shows no label, New course shows "Course name" under
   "What is the course called?".
5. **Help link** "How to do this step", only when the article exists (section 10).
6. **Footer**: Back link · Stop · Next/Publish (section 4).

- Field widths: short answers 192px (`--pw-size-field-short`), dates 256px
  (`--pw-size-field-date`), names and text the full 640px.
- "(optional)" appears once, after the label, in the muted caption style. Never put
  "(optional)" in the label words too: the kit's `Field` adds it to every field that is not
  required. *Don't:* "Note for the email (optional) (optional)". `src/designRules.test.tsx`
  fails if any label but `common.field.optional` says "(optional)" or "(opcional)".
  Search boxes (`TextField type="search"`) never say "(optional)".
- If a step's list is empty, the step says why and what to do, with a link: "No programs are
  ready. Publish a program first." + **Go to Programs**. *Don't:* New event step 1, which shows
  a question, a hint, and no field at all.
- Errors appear under the field in `--pw-color-status-danger-text` with an icon, and a summary
  notice at the top of the step on Next. A service error on Publish shows the service's own
  plain-words label (the engine maps it with `labeledErrorKey`, the same as `apiErrorKey`).
- The page around a wizard still has its `h1` and a one-line intro (section 10).

## 7. Tables and paging

- Every table has a caption (`h2` size). Put the count in it: "People on this shift (4)".
- **Page size 25.** Show the pager only when there is more than one page:
  **Previous** · "Page 2 of 4" · **Next**, left-aligned under the table, 16px above.
  Lists that can grow without bound (Inbox, Credentials, Calendar) page on the server.
- Sorting: a plain button in the column header with the direction in words ("When, soonest
  first"). *Don't:* a "Latest first" button with a swap icon that leaves you guessing the
  current order.
- Selection: a 48px first column of 24px checkboxes; the header checkbox is labeled
  "Pick all on this page". When one or more rows are picked, a bar appears above the table:
  "3 picked" + the bulk actions. *Don't:* "Pick it 0 picked" (Credentials).
- Dates in tables use the short form: **Sat, Mar 6** and **9:00 AM–12:00 PM** on a second,
  muted line. Never show raw ISO text: format with the translator's `formatDate` and
  `formatDateTime`, which read ISO moments, `YYYY-MM-DD`, and `Date`.
- Counts read as words: "4 of 12 filled". Flag overfill ("5 of 4") with a warning badge.
- **Under 640px every table becomes a stack of cards**: the row's main text first, each other
  column as "Label value" (the kit `Table` adds `data-label` to each cell), actions at the
  bottom. Screens get this for free by using `Table`; don't build tables by hand.
- Status badges never wrap: "3 new" stays on one line (`white-space: nowrap`).

## 8. Plain-language copy

- Grade 6 or lower (standing rule 8). Short sentences. Say "you".
- **Same thing, same words.** The menu item, the page title, and the Home button use the
  same words. *Don't:* menu "Check people in" opens "Door"; "Find a shift" opens "Sign up for a
  shift"; "Inbox" opens "Messages from volunteers".
- Buttons start with a verb: **Add a shift**, **Check in**, **Approve 3**.
- Name the thing, not the system: "Shift" not "Assignment record"; never an API name.
- Errors say what happened and what to do: "We couldn't save the program. Check your
  connection and press Save again." Never "Something went wrong" alone.
- Numbers as digits. Dates as "Saturday, March 6" in sentences and "Sat, Mar 6" in tables.
- No placeholder text in shipped screens or sample data that reads as a bug ("Sample contact
  name"). Mock fixtures for screenshots use believable names.
- All words live in `score/labels/<module>.yaml`; nothing literal in JSX.

## 9. Loading, empty, and error states

| State | What the user sees | Kit part |
| --- | --- | --- |
| Loading, under 300ms | Nothing changes (no flash) | |
| Loading, over 300ms | The table frame with 3 grey placeholder rows, or "Loading shifts…" with a spinner where the content will go. The page header and toolbar stay put. | `Table state="loading"` |
| **Empty** | Centered in the table or card, 48px padding: one line that says **what this is** and **what to do next**, then **one plain button** that does it. | `Table emptyMessage` + `emptyAction` |
| Empty because of a filter | "No messages match "Kim"." + **Clear the search** | same |
| Error | Red notice in the area that failed, plain words, **Try again** button. Keep the rest of the page working and keep the user's filters. | `Table state="error"` + `onRetry`, `Notice tone="danger"` |
| Success | A toast for 6 seconds, or a green notice when the page also changed | `useToast` |

Empty-state examples:

- *Do:* "No shifts this week. Add one, or plan a schedule that repeats." + **Add a shift**
- *Don't:* "No shifts this week." (Calendar today)
- *Do:* "No programs yet. A program holds the roles people sign up for." + **New program**
- *Don't:* "You have no programs yet."

## 10. In-app help

Three parts are required on every screen, and all of them are labels in `score/labels`:

1. **A one-line intro under every page title**, wizards included: what the screen is for, at
   most 140 characters, key `<module>.intro`. "Set up shifts that repeat, like every Saturday
   morning. You can check them before they go live." *Don't:* the five wizard pages that have
   a title and no intro.
2. **Help text on every wizard step**: the one-line hint under the question (`hintKey`,
   required for every step). The engine already gives the Check step its hint.
3. **Empty states that say what to do next**, with a button (section 9), key
   `<module>.<list>.empty` and `<module>.<list>.emptyAction`.

And the links must lead somewhere:

- Every Console route names its article (`help` on `ConsoleScreenRoute`); the shell's Help
  button opens it, and falls back to *Find your way around the Console*. Every wizard step's
  `helpStep` points at a real step of its article. `src/designRules.test.tsx` fails if any
  route, `usePageHelp` slug, or wizard step points at an article or step that doesn't ship.
- Articles live in `docs/how-to/` (template `_TEMPLATE.md`, checked by `npm run docs:lint`),
  are built into the `PW_Help` static resources by `npm run generate`, and open inside the
  Console at `#/help` (all articles) and `#/help/<slug>` (one article). A new screen ships with
  at least a stub article: one step per wizard step, a screenshot per step.
- Optional: a "?" `HelpLink` next to a field whose meaning isn't obvious (Who checks hours).

## 11. Accessibility basics (WCAG 2.1 AA)

- Contrast: only token pairs listed in `tokens.json` `contrast`; the generator fails below
  4.5:1 for text and 3:1 for edges and icons. Computed colors (`color-mix`) are not checked,
  so don't use them for text or buttons.
- Focus: the 3px ring (`--pw-focus-ring`) on every interactive control. Headings that receive
  focus on navigation (`h1 tabIndex=-1`) show no ring. *Don't:* the dark box around every page
  title on load.
- Targets at least 44 by 44px (`--pw-size-control`), checkboxes included.
- Labels on every control; label-in-name for buttons (section 5); color never alone (badge =
  color + icon + words).
- Keyboard: every task can be done by keyboard in reading order; dialogs trap and return focus.
- Live regions exist before their message arrives, and add no layout while empty (section 2).
- Respect `prefers-reduced-motion` (tokens already set durations to 0).
- Test with the axe check in `src/test/axe.ts` and the keyboard harness on every screen.
  `src/designRules.test.tsx` runs axe on every Console route; `npm run check:layout` runs it
  again in a real browser.

## Definition of done for screen cards

A Console screen or portal page card is not done until every box is ticked. Paste this into the
pull request. Boxes marked **(auto)** are checked by a test or script; the rest a reviewer
checks against the screenshots.

**Layout**

- [ ] **(auto)** No sideways scroll at 1400px and 390px: `npm run check:layout` (Console, dev
      server running on mock data)
- [ ] Starts at the same left edge as every other page; no screen-level `max-width`, margin, or
      padding around the page
- [ ] Page header: icon tile, eyebrow, title, one-line intro (section 3)
- [ ] Tables use the kit `Table` (caption with count, short dates, stack on phones)

**Buttons**

- [ ] **(auto)** At most one blue button in the page (dialogs count on their own):
      `src/designRules.test.tsx` and `npm run check:layout`
- [ ] Row actions plain; visible button words 3 or fewer; every button has words and an icon
- [ ] Disabled buttons use the kit's disabled look and say why nearby

**Words**

- [ ] Every string is a label in `score/labels`; grade 6 or lower
- [ ] **(auto)** No label says "(optional)"; the kit adds it: `src/designRules.test.tsx`
- [ ] Menu words = tab or subnav words = page title = Home link words
- [ ] Every empty state says what to do next and has a button that does it

**Help**

- [ ] **(auto)** The route names a help article that ships, and every wizard `helpStep` exists:
      `src/designRules.test.tsx`
- [ ] **(auto)** The article passes `npm run docs:lint` (one sentence per step, a screenshot per
      step, grade 6, click-through link to this screen)
- [ ] The article's screenshots show this screen as it ships

**Accessibility**

- [ ] **(auto)** axe finds nothing on the route: `src/designRules.test.tsx` and
      `npm run check:layout`
- [ ] **(auto)** Only `--pw-*` tokens; no new colors outside `tokens.json` (`styles.test.ts`)
- [ ] Keyboard only: every task can be done in reading order; focus is visible
- [ ] Loading, empty, and error states shown in the screenshots, at 1400px and 390px
