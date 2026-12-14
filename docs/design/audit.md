# Design audit, December 13, 2026

Every Console screen and portal page on `m1/preview`, measured against
[the design standard](standard.md).

**How the screens were captured.** Playwright, headless Chromium, 1400 by 900 (desktop) and
390 by 844 (phone). Live Console screens came from the preview scratch org; screens not yet
deployed there, and every portal page, came from the bundles' local `vite` dev servers, which
answer from the generated mock fixtures. The pictures are kept outside the repository, in the
shared preview folder, under `design-audit/`:

- `design-audit/org/<route>.png`: live Console, real sample data (11 screens plus not-found).
  Training, Training new, Credentials, Inbox, and Settings aren't deployed to the org yet.
- `design-audit/local/console-<route>.png` and `portal-<route>[-mobile].png`: mock data.
- `design-audit/local/console-help-*.png`: what the Help button and a step's help link show.

**Severity.** **Blocks use**: someone can't finish the task. **Looks broken**: the task works
but the screen looks wrong or untrustworthy. **Polish**: off-standard, small.

## Summary

24 screens: 18 Console (including Home and Not found), 6 portal.

| Help part (standard section 10) | Screens with a gap |
| --- | --- |
| One-line intro under the title | **6 of 24** lack one: New schedule, New program, New event, New course, Settings, and portal Sign in (the page doesn't exist). Portal Home has an intro that gives no direction. |
| Help text on every wizard step | **0 of 30 steps** lack a hint line (5 wizards: 8 + 4 + 7 + 5 + 6 steps; the engine gives Check its own hint). But **30 of 30** "How to do this step" links and all 18 Console Help buttons open "There is no help page for this yet.": the help index holds one article, about setting up a development org. |
| Empty states that say what to do next | **15 empty states** across 13 screens. **0** offer a button (`emptyAction` is never used). **9** don't say what to do next (Calendar, Programs, Events, Door, Training, Shift roster, Person schedule x2, Cover requests). Portal Home is empty with no next step. Console Home's "No tasks are ready yet" has none either. |

### Top 10 issues

1. **Help leads nowhere** (blocks use, all screens). Every Help button and step link says
   "There is no help page for this yet." `docs/how-to` has only `set-up-a-development-org`.
2. **Console menu doesn't fit** (looks broken, all Console screens). 15 links (Home plus 14 tasks) in one row:
   at 1400px wide the page is 1980px wide and scrolls sideways; labels wrap to three lines
   ("Start a / new / program"); on a phone the header is 1480px wide with no Menu button.
3. **Portal Sign in goes to "We can't find that page"** (blocks use). The header's Sign in
   link has no page on this branch, so a signed-out volunteer can't get in.
4. **Blue everywhere, so nothing stands out** (looks broken). Home shows 14 solid blue
   buttons; Today puts a blue Check in on every row beside the blue Close out shift; Person
   schedule uses a blue button as the selected Upcoming toggle; portal My training has a blue
   button per row.
5. **Tables break on phones** (blocks use, portal). Sign up for a shift and My training cut
   off columns and squeeze "Take the quiz" into a 40px column of single letters.
6. **Raw machine dates** (looks broken, Inbox): "2027-03-06T15:00:00.000Z 2027-03-06T15:00:00.000Z".
7. **New event step 1 shows no list** (blocks use) when no program is ready, and doesn't say
   why or where to go.
8. **Two looks for one product** (looks broken, portal). The portal's blue button is
   recolored to the brand accent (`PortalLayout.css`), against the tokens rule that Go is never
   brandable; and its three pages use three different left edges (16, 60, and 76px) and title
   gaps.
9. **A dark box around every page title on load** (looks broken). Focus is moved to the `h1`
   and shows the 3px focus ring, which reads as a text field.
10. **Long, repeated button words** (polish, many tables): "Check in Sample contact name",
    "Open the messages with Sample contact name", "Check Sample name from Sample contact name"
    stretch rows and wrap. Keep the words short and put the name in `aria-label`.

Also common: wizard pages centered while list pages are left-aligned (two left edges); two menu
items lit at once (Programs and Start a new program); menu words that don't match page titles;
toolbars whose controls don't share a baseline; 13px browser checkboxes next to 24px ones.

---

## Console

### Shell (every Console screen)

Pictures: any Console picture; `design-audit/local/console-today-mobile.png`.

| Issue | Severity |
| --- | --- |
| 15 menu links in one row overflow at 1400px; page becomes 1980px wide | Looks broken |
| Menu labels wrap to two or three lines | Looks broken |
| No folded menu under 1024px; phone layout scrolls sideways | Blocks use (phone) |
| Two items active on child routes (`/programs/new` lights Programs and Start a new program) | Polish |
| Menu words differ from page titles: Check people in / Door, Plan a schedule / New schedule, Inbox / Messages from volunteers, Settings / Change Portwood settings, Credentials / Credentials to check | Polish |
| Focus ring box around the `h1` on load | Looks broken |
| Help button opens "There is no help page for this yet." | Blocks use (help) |

### Home `#/`

Pictures: `org/home.png`, `local/console-home.png`.
Intro: yes. Empty states: drafts yes ("You have nothing left to finish."), tasks no next step.

| Issue | Severity |
| --- | --- |
| 14 solid blue task buttons in one tall column; no hierarchy, no "start here" | Looks broken |
| In the org, Finish what you started shows "Something went wrong" (drafts call fails) | Blocks use |
| A draft row says "You can't open this one here yet." with no way to open or delete it | Polish |
| Right card is mostly empty space beside a 1000px-tall left card | Polish |

### Today `#/today`

Pictures: `org/today.png`, `local/console-today.png`, `local/console-today-mobile.png`.
Intro: yes. Empty state: yes ("Add a walk-in when someone comes"), no button. Day with no
shifts: "No shifts on this day." with no next step.

| Issue | Severity |
| --- | --- |
| Blue Check in / Check out in every row plus blue Close out shift: several primaries | Looks broken |
| 112px gap between the pickers and the table (empty live regions in the page stack) | Looks broken |
| Row buttons repeat the full name ("Undo for Victor Nakamura") | Polish |
| "(optional)" on Day and Shift, which always have a value | Polish |
| No count of who is here, done, or missing; you read every badge | Polish |
| On a phone the action column is cut off | Blocks use (phone) |

### Calendar `#/calendar`

Pictures: `org/calendar.png`, `local/console-calendar.png`.
Intro: yes. Empty state: "No shifts this week." (no next step).

| Issue | Severity |
| --- | --- |
| Named Calendar but it's a list; long dates ("Wednesday, December 9, 2026, 10:30 AM–12:30 PM") wrap | Polish |
| "5 of 4" overfill shown as plain text; "4 of / 10" wraps | Polish |
| 13px browser checkboxes; no bulk bar until something is picked, so the Pick column has no visible purpose | Polish |
| Status "Done" uses the info (blue) badge; Open uses green; tones don't follow meaning | Polish |

### Shift roster `#/shifts/roster?shift=…`

Pictures: `local/console-shifts-roster.png`, `local/console-shifts-roster-noshift.png`, `org/shifts-roster.png`.
Intro: yes. Empty state: "No one is on this shift yet." (no next step, no Add people button).

| Issue | Severity |
| --- | --- |
| Shift name and place are loose body lines between the intro and the table | Polish |
| Without a shift: a full-width 1280px "Go to the Calendar" button | Polish |
| Columns sized oddly (Person 660px wide, Rating empty) | Polish |

### Person schedule `#/people/<id>/schedule`

Pictures: `local/console-people-schedule.png`. Intro: yes. Empty states: two, no next step.

| Issue | Severity |
| --- | --- |
| Upcoming / Past toggle uses the blue Go button for "selected" | Looks broken |
| Title "Schedule for …" has no way back to the person or the Console page it came from | Polish |

### New schedule `#/schedules/new` (wizard, 8 steps)

Pictures: `org/schedules-new.png`, `local/console-schedules-new.png`.
Intro: **no**. Step hints: 8 of 8. Help link: dead.

| Issue | Severity |
| --- | --- |
| No intro under "New schedule" | Polish (help gap) |
| 8-step bar wraps, "Check" alone on a second line | Looks broken |
| Wizard column centered (left edge 380px) while list pages start at 60px | Polish |
| "How to do this step" opens no article | Blocks use (help) |

### Programs `#/programs`

Pictures: `org/programs.png`, `local/console-programs.png`.
Intro: yes. Empty state: "You have no programs yet." (no next step).

| Issue | Severity |
| --- | --- |
| Rows don't open anything; no way to edit a program from its list | Blocks use |
| Empty state has no New program button | Polish (help gap) |

### New program `#/programs/new` (wizard, 4 steps)

Pictures: `org/programs-new.png`, `local/console-programs-new.png`. Intro: **no**. Hints: 4 of 4.

| Issue | Severity |
| --- | --- |
| No intro | Polish (help gap) |
| Field has no visible label while New course shows one: inconsistent wizards | Polish |
| Two menu items active | Polish |

### Events `#/events`

Pictures: `org/events.png`, `local/console-events.png`.
Intro: yes. Empty state: no next step.

| Issue | Severity |
| --- | --- |
| "Latest first" sort is a button with a swap icon; the current order isn't stated | Polish |
| Rows don't open anything | Blocks use |

### New event `#/events/new` (wizard, 7 steps)

Pictures: `org/events-new.png`, `local/console-events-new.png`. Intro: **no**. Hints: 7 of 7.

| Issue | Severity |
| --- | --- |
| Step 1 shows the question and hint but no list when no program is ready, and no way forward | Blocks use |
| Extra 24px above the step bar compared with the other wizards | Polish |
| 7-step bar wraps | Looks broken |

### Door `#/events/door`

Pictures: `org/events-door.png`, `local/console-events-door.png`.
Intro: yes. Empty state: "You have no events today." (no next step).

| Issue | Severity |
| --- | --- |
| Page title "Door" vs menu "Check people in" | Polish |
| Sort button on a list that usually has one or two rows | Polish |

### Swaps and cover `#/swaps`

Pictures: `org/swaps.png`, `local/console-swaps.png`.
Intro: yes. Empty states: swaps yes ("You are all caught up"), cover requests no.

| Issue | Severity |
| --- | --- |
| "Note for the email (optional) (optional)" | Looks broken |
| Sort, count text, and Pick all don't share a baseline | Polish |
| Note field and Approve / Decline sit under the table with no grouping; unclear they act on picked rows | Polish |
| Approve is enabled with 0 picked | Polish |

### Training `#/training`

Pictures: `local/console-training.png` (not deployed to the org).
Intro: yes. Empty state: no next step.

| Issue | Severity |
| --- | --- |
| Rows don't open the course | Blocks use |
| Menu has both Training and New course as top-level links | Polish |

### New course `#/training/new` (wizard, 5 steps)

Pictures: `local/console-training-new.png`. Intro: **no**. Hints: 5 of 5.

| Issue | Severity |
| --- | --- |
| No intro | Polish (help gap) |
| Repeats the question as a field label ("What is the course called?" / "Course name") | Polish |

### Credentials to check `#/training/credentials`

Pictures: `local/console-training-credentials.png`.
Intro: yes. Empty state: yes (says new uploads show here), no button needed.

| Issue | Severity |
| --- | --- |
| Pick-all checkbox labeled "Pick it" | Looks broken |
| "Approve the picked ones" is blue and enabled with 0 picked | Polish |
| Row button "Check Sample name from Sample contact name" is 430px wide | Polish |

### Inbox `#/inbox`

Pictures: `local/console-inbox.png`. Intro: yes. Empty state: yes, no button.

| Issue | Severity |
| --- | --- |
| Raw ISO dates in the When column | Looks broken |
| "3 new" badge wraps to two lines | Looks broken |
| Search box, Only show unread, and Find on three baselines; Find uses a list icon | Polish |
| Page title "Messages from volunteers" vs menu "Inbox" | Polish |

### Settings `#/settings` (wizard, 6 steps)

Pictures: `local/console-settings.png`. Intro: **no**. Hints: 6 of 6.

| Issue | Severity |
| --- | --- |
| No intro | Polish (help gap) |
| Nine feature checkboxes with no line saying what each one turns on | Polish |
| Settings as a 6-step wizard means changing one thing takes six screens | Polish |

### Not found `#/<unknown>`

Pictures: `org/not-found.png`, `local/console-not-found.png`. Intro: yes. No issues beyond the shell.

---

## Portal

### Shell (every portal page)

| Issue | Severity |
| --- | --- |
| Go button recolored to the brand accent (`PortalLayout.css` sets `--pw-color-action-primary-bg`) | Looks broken |
| Active menu item is a filled brand-color button, so it competes with the page's real button | Polish |
| Sign in link opens Not found | Blocks use |
| Phone header: org name and greeting on two rows, greeting centered | Polish |

### Home `#/` (signed out and signed in)

Pictures: `local/portal-home*.png`, `local/portal-home-signed-out*.png`.
Intro: "Pick a page from the menu to get started." The page is otherwise empty.

| Issue | Severity |
| --- | --- |
| An empty page: no next shift, no "Find a shift" button, nothing for a new volunteer | Looks broken |

### Sign in `#/sign-in`

Pictures: `local/portal-sign-in*.png`. The route isn't on this branch (IDN-004 is separate).

| Issue | Severity |
| --- | --- |
| "We can't find that page" from the header's own Sign in link | Blocks use |

### Sign up for a shift `#/shifts`

Pictures: `local/portal-shifts.png`, `local/portal-shifts-mobile.png`.
Intro: yes (not in the standard intro style). Empty state: "Check back soon." (no next step).

| Issue | Severity |
| --- | --- |
| Table cuts off "Spots left" on a phone | Blocks use (phone) |
| 16px left edge, while Home and My training use 60px | Looks broken |
| Sort select stretches 1368px wide, flush under the intro with no gap | Polish |
| Menu "Find a shift" vs title "Sign up for a shift" | Polish |

### Swap a shift `#/swaps`

Pictures: `local/portal-swaps*.png`. Intro: yes. Empty state: says nothing to do next.

| Issue | Severity |
| --- | --- |
| 76px left edge and a 56px gap under the title, unlike other pages | Polish |
| Count text and the sort field on different baselines | Polish |
| Full-width "Take this shift" bar button in each card | Polish |

### My training `#/training`

Pictures: `local/portal-training*.png`. Intro: yes. Empty states: yes, both say what to do.

| Issue | Severity |
| --- | --- |
| Phone: "Take the quiz for Sample name" squeezed into a narrow column, one word per line | Blocks use (phone) |
| A blue button in every course row | Polish |
| "Upload" alone doesn't say what you upload | Polish |

### Not found

Pictures: `local/portal-not-found*.png`. Full-width 1280px "Go to Home" button. Polish.
