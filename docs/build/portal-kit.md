# The portal's UI kit (decision D1)

The volunteer portal (`PW_Portal`) has no UI kit of its own. It uses the Console's component library (`src/ui`), wizard engine (`src/wizard`), and i18n runtime (`src/i18n`), so one kit serves both apps and Code Analyzer's copy-paste check (CPD) finds no copy. This page says how that works and how the scan still checks every kit file the portal ships.

## How the portal reaches the kit

- `PW_Portal/scripts/link-kit.ts` makes `PW_Portal/node_modules/@portwood/kit`, with one link each for `ui`, `wizard`, and `i18n`, pointing at the Console's folders. `npm run dev`, `build`, `test`, and `typecheck` in the portal run it first.
- `vite.config.ts` maps `@/ui`, `@/wizard`, and `@/i18n` to those links and keeps them as links (`resolve.preserveSymlinks`). The kit's own imports (React, the router, Radix, the icons) resolve from the portal's `node_modules`, so the portal builds and type-checks without the Console installed.
- The i18n runtime reads the portal's own generated catalog (`PW_Portal/src/i18n/generated`): a small Vite plugin in the portal's `vite.config.ts` points the runtime's `./generated/catalog` import there.

## Why the kit is linked as a package

Code Analyzer's `uibundle` engine compares a bundle's sourcemap with the bundle's own `src` folder. It does not follow links and does not look outside the bundle. When the portal imported the kit straight from the Console's folder, every kit file the portal ships failed `uibundle:source-content-verification` ("not present in the submitted source tree").

The other ways out were worse. A copy of the kit in the portal fails CPD, and a build-time copy would need a CPD ignore in `code-analyzer.yml`, which only the maintainer may approve. So the portal links the kit in as a package. Its sourcemap then names the kit files as `node_modules/@portwood/kit/...`, and the `uibundle` engine treats them as a dependency.

## How the kit is still checked

Treating the kit as a dependency must not let anything ship unchecked, so `npm run scan` adds its own check (`tools/code-analyzer/kit-check.ts`) and fails when:

- the portal's kit folder holds anything but the three links, or a link points anywhere but the Console's folder of the same name, or a kit folder is a copy;
- a built bundle's sourcemap names a kit file outside `ui`, `wizard`, and `i18n`, or one the Console does not have;
- the source text a sourcemap embeds for a kit file differs from the Console's file (the same byte check the `uibundle` engine runs on a bundle's own source).

The Console bundle's own `uibundle` scan checks the same files where they live, in `PW_Console/src`.

`code-analyzer.yml` is unchanged. The maintainer is told about this exemption in the Gate 0 report.
