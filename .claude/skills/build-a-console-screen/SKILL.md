---
name: build-a-console-screen
description: Build a screen in the Portwood Console (the React staff app) from its score definition, on mocks first, as a wizard when the task repeats. Use for any change under uiBundles/PW_Console/src.
---

# Build a Console screen

The Console is a React 19 + TypeScript (strict) + Vite app in `force-app/core/main/default/uiBundles/PW_Console`.

## Recipe

1. **Read the score.** Screens are per screen, not per module. Each screen has its own key (for example `hours-approve`): it is defined in `score/screens/<key>.yaml`, its words come from `score/labels/<key>.yaml`, and its code lives in `src/screens/<key>/` with the route in `src/screens/<key>/route.tsx`. Its data comes from the contract its card names in `score/contracts/<module>.yaml`. Your task card lists which files under `src/` you may change.
2. **Generate.** Run `npm run generate` so the typed client (`src/api/generated`), the mocks (`src/api/mocks`), the message catalog (`src/i18n`), and the fixtures exist for your contract.
3. **Build on mocks first.** Take the client as a prop or from context, so a test or the live app can hand in its transport.
   - On mocks, use `createConsoleClient(createMockTransport())` from `src/api/mocks`. Override one operation's answer with `handlers`, make it fail with `failures: { 'Hours.approveTimeEntries': 'PW_Error_Not_Authorized' }`, and build typed data with `sample('ShiftView', { name: 'Food bank' })`.
   - Switch to the live client only when the card says the service is merged: `createConsoleClient(createRestTransport())` from `src/api/generated`. The screen's calls do not change.
4. **Use only the kit.** Components from `src/ui`, wizards from `src/wizard`, styles from the CSS variables generated from `score/design/tokens.json`. APIs: see `src/ui/README.md` and `src/wizard/README.md` (owned by the design system track). No other UI library, no CDN, no web fonts.
5. **Repeated tasks are wizards.** One question per step, a one-line hint, plain words (grade 6 or lower), one blue button to go, one red Stop button that saves a draft, Back as a plain link, smart defaults, errors on the step, and a review step before Publish.
6. **No hard-coded text.** Every string comes from `src/i18n`. Add new strings to `score/labels`, then regenerate.
7. **Data access** only through the generated client. Never write a raw query in a screen.
   - The live transport posts each call to the generated Apex REST resource `/services/apexrest/portwood/v1/console/<module>/<operation>` through the Data SDK's `sdk.fetch`, which adds the CSRF token (decision 0002, `docs/decisions/0002-console-apex-transport.md`).
   - The Console cannot call `@AuraEnabled` Apex: it runs on its own domain, where Aura calls are refused. Do not import `@salesforce/apex`, and do not call `fetch` yourself.
   - Every failure reaches the screen as `PwApiError` with a `labelKey`. Show the label's words on the step. A user without the right permission set gets `PW_Error_Not_Authorized`; a service not built yet gets `PW_Error_Not_Implemented`.
   - The client holds only staff operations. If the screen needs one that is not there, the contract needs the `staff` caller: ask the conductor.
8. **Accessible.** A label on every control, keyboard-only use, visible focus, and every button has words and an icon.
9. **Route and deep link.** Give the screen a hash route (`#/shifts/new`) in `src/screens/<key>/route.tsx`. Its deep link is `{{org}}/app/c__PW_Console#/<route>` (the path `/app/c__PW_Console#/<route>`); the how-to article and the help panel use it. `/lightning/n/PW_Console` does not open the app.
10. **Help panel.** Link the screen to its article slug so the help panel opens it. The panel reads `PW_Help/index.json` (built by `tools/generators/help/index.ts`); its `screens` map is keyed by the deep link path.
11. **Tests.** Vitest and Testing Library with data from `src/test/fixtures`. Every wizard gets the blue-button test (required answers only, blue button only, reaches Publish) and a keyboard-only test.
12. **Article.** Write or update the how-to article and its capture file (see the `write-a-how-to-article` skill).
13. **Check.** Prettier, ESLint, Vitest, and Code Analyzer (including the `uibundle` scan) clean with no suppressions. Then `git commit -s`.
