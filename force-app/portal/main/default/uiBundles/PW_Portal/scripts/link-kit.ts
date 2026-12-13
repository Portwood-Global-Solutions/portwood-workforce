// Links the Console's UI kit into this bundle as node_modules/@portwood/kit (decision D1).
//
//   node scripts/link-kit.ts
//
// The portal uses the Console's src/ui, src/wizard, and src/i18n with no copy. They are linked
// here, one symlink per folder, so the built portal's sourcemap names them as a package
// (node_modules/@portwood/kit/...). Code Analyzer's uibundle engine checks only a bundle's own
// src folder, and it reads the kit's source where it lives, in the Console bundle. The repo's scan
// (tools/code-analyzer/kit-check.ts) then proves every kit file the portal ships is byte for byte
// the Console's. See docs/build/portal-kit.md.
//
// npm run dev, build, test, and typecheck run this first. It is safe to run again.

import {
  lstatSync,
  mkdirSync,
  readlinkSync,
  rmSync,
  symlinkSync,
} from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const BUNDLE = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const CONSOLE_SRC = resolve(
  BUNDLE,
  '../../../../../core/main/default/uiBundles/PW_Console/src'
);
export const KIT_FOLDERS = ['ui', 'wizard', 'i18n'] as const;
export const KIT_LINK = join(BUNDLE, 'node_modules', '@portwood', 'kit');

function currentTarget(path: string): string | null {
  try {
    return lstatSync(path).isSymbolicLink() ? readlinkSync(path) : '';
  } catch {
    return null;
  }
}

export function linkKit(): void {
  mkdirSync(KIT_LINK, { recursive: true });
  for (const folder of KIT_FOLDERS) {
    const link = join(KIT_LINK, folder);
    const target = relative(KIT_LINK, join(CONSOLE_SRC, folder));
    const now = currentTarget(link);
    if (now === target) continue;
    if (now !== null) rmSync(link, { recursive: true, force: true });
    symlinkSync(target, link, 'dir');
  }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  linkKit();
}
