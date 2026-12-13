# Portwood Console (`PW_Console`)

The staff app for Portwood Workforce: a React UI bundle with a CustomApplication target, opened from the App Launcher as **Portwood Console**.

## Layout

| Path                                   | What                                                                                                     | Owner                                        |
| -------------------------------------- | -------------------------------------------------------------------------------------------------------- | -------------------------------------------- |
| `src/ui/`                              | The Portwood component library: buttons, fields, cards, stat tiles, tables, toasts, dialogs, steps, help | design                                       |
| `src/wizard/`                          | The wizard engine, its adapters, and the blue-button and keyboard-only test harnesses                    | design                                       |
| `src/i18n/`                            | The message runtime; `src/i18n/generated/` holds the catalog built from `score/labels/*.yaml`            | design (runtime), labels generator (catalog) |
| `src/styles/tokens.css`                | CSS variables generated from `score/design/tokens.json`                                                  | tokens generator                             |
| `src/api/generated/`, `src/api/mocks/` | The typed client and its mocks                                                                           | contracts generator                          |
| `src/test/fixtures/`                   | Shared test data                                                                                         | fixtures generator                           |
| `src/pages/`, `src/demo/`              | Console pages; the demo wizard proves the engine end to end                                              | design (Movement 0)                          |
| `src/console/`                         | Console wiring: routes, deep links, adapters; `generated/helpIndex.ts` comes from `npm run help:sync`    | design                                       |

## Commands

Run from this folder (Node 22.18 or later):

```bash
npm install
npm run build        # sync the help index, type-check, then build dist/ with source maps
npm test             # Vitest and Testing Library (add -- --coverage for the coverage gate)
npm run lint         # ESLint, including jsx-a11y and the no-literal-strings rule
npm run format:check # Prettier
npm run help:sync    # copy PW_Help/index.json into src/console/generated/helpIndex.ts
```

Deploy the built bundle and the app after a build. Until the portal bundle exists, deploy these
paths rather than the whole `force-app/core` package directory:

```bash
sf project deploy start --target-org <alias> \
  --source-dir force-app/core/main/default/uiBundles/PW_Console \
  --source-dir force-app/core/main/default/applications/PW_Console.app-meta.xml \
  --source-dir force-app/core/main/default/staticresources
```

A user sees the app once a permission set grants it (`score/permissions/console.yaml` adds it to the
staff permission sets).

## Opening the Console

The App Launcher item **Portwood Console** opens the bundle on its own host, in a new tab:

```text
https://<my-domain>--c.<instance>.my.salesforce.app/app/c__PW_Console#/<route>
```

The app uses hash routes, so every screen has a deep link. From a Lightning page, link to
`/app/c__PW_Console#/<route>` on the org's Lightning host; Salesforce redirects to the bundle host
and keeps the hash. `consoleDeepLink(route)` in `src/console/consoleUrls.ts` builds that path, and
help articles write it as `{{org}}/app/c__PW_Console#/<route>`. `/lightning/app/c__PW_Console` and
`/lightning/n/...` do not open the bundle.

The bundle host is a different origin from the org, so a script there cannot `fetch` `/resource/...`
files. Images and links to the org work. That is why the help index is built in (see
`src/ui/README.md`).

## Screenshots

`npm run screenshots:design -- --org <alias>` opens the Console from the App Launcher in a scratch
org (Playwright; set `PW_BROWSER_CHANNEL=chrome` to use an installed Chrome) and saves each step of
the demo wizard to `docs/build/screenshots/design/`. The login URL comes from the Salesforce CLI at
run time and is never stored, and the Salesforce "Logged in as" line is hidden in every picture.

## Rules for screens

- Use only `src/ui` components and `src/wizard` (see their READMEs); style only with `var(--pw-*)` tokens.
- Every word comes from the catalog through `useI18n().t(key)`; ESLint rejects literal text in JSX.
- Every task done more than once is a wizard. Give it a blue-button test with `expectBlueButtonReachesPublish` and a keyboard test with `expectKeyboardOnlyReachesPublish` from `src/wizard/testing`.
- Call `usePageHelp(slug)` on each page so the Help button opens its how-to article.
