// Proves the portal ships only the Console's own UI kit, unchanged (decision D1, docs/build/portal-kit.md).
//
// The portal uses the Console's src/ui, src/wizard, and src/i18n through links in
// PW_Portal/node_modules/@portwood/kit. Code Analyzer's uibundle engine checks a bundle's sourcemap
// against that bundle's own src folder only, and treats anything under node_modules as a
// dependency, so it does not compare the kit files the portal ships with their source. This check
// does, and a scan fails on any problem it finds:
//
// - the kit folder holds only links named ui, wizard, and i18n, each to the Console's folder of the
//   same name;
// - every kit file a built bundle's sourcemap names is in one of those three folders, exists in
//   the Console's src, and its embedded source is byte for byte that file (line endings and outer
//   whitespace aside, as the uibundle engine compares).
//
// The Console bundle's own scan checks the same files where they live.

import { existsSync, lstatSync, readdirSync, readFileSync, realpathSync } from 'node:fs';
import { join, relative } from 'node:path';

export const KIT_PACKAGE = 'node_modules/@portwood/kit';
export const KIT_FOLDERS = ['ui', 'wizard', 'i18n'];
export const CONSOLE_SRC = 'force-app/core/main/default/uiBundles/PW_Console/src';

const KIT_SOURCE = /(?:^|\/)node_modules\/@portwood\/kit\/(.+)$/;

/** A sourcemap's fields this check reads. */
export interface KitSourceMap {
    sources?: (string | null)[];
    sourcesContent?: (string | null)[];
}

function sameText(a: string, b: string): boolean {
    const clean = (text: string): string => text.replace(/\r\n?/g, '\n').trim();
    return clean(a) === clean(b);
}

/** Problems with a bundle's kit links (none when the bundle has no kit folder). */
export function kitLinkProblems(root: string, bundle: string): string[] {
    const kit = join(root, bundle, KIT_PACKAGE);
    if (!existsSync(kit)) return [];
    const problems: string[] = [];
    for (const name of readdirSync(kit).sort()) {
        const link = join(kit, name);
        const where = `${bundle}/${KIT_PACKAGE}/${name}`;
        if (!KIT_FOLDERS.includes(name)) {
            problems.push(`${where} is not one of the kit folders (${KIT_FOLDERS.join(', ')}).`);
            continue;
        }
        if (!lstatSync(link).isSymbolicLink()) {
            problems.push(`${where} must be a link to ${CONSOLE_SRC}/${name}, not a copy.`);
            continue;
        }
        const expected = join(root, CONSOLE_SRC, name);
        if (!existsSync(link) || !existsSync(expected) || realpathSync(link) !== realpathSync(expected)) {
            problems.push(`${where} must link to ${CONSOLE_SRC}/${name}.`);
        }
    }
    return problems;
}

/** Problems with the kit files one sourcemap names. `mapFile` is repo-relative, for messages. */
export function kitSourceProblems(root: string, mapFile: string, map: KitSourceMap): string[] {
    const problems: string[] = [];
    const sources = map.sources ?? [];
    sources.forEach((source, index) => {
        const match = source ? KIT_SOURCE.exec(source.replace(/\\/g, '/')) : null;
        if (!match) return;
        const inKit = match[1] ?? '';
        const folder = inKit.split('/')[0] ?? '';
        if (!KIT_FOLDERS.includes(folder) || inKit.split('/').includes('..')) {
            problems.push(`${mapFile} ships ${source}, which is not in the kit folders (${KIT_FOLDERS.join(', ')}).`);
            return;
        }
        const file = join(root, CONSOLE_SRC, inKit);
        if (!existsSync(file)) {
            problems.push(`${mapFile} ships ${source}, but ${CONSOLE_SRC}/${inKit} does not exist.`);
            return;
        }
        const embedded = map.sourcesContent?.[index];
        if (typeof embedded !== 'string') {
            problems.push(`${mapFile} ships ${source} without its source text, so it cannot be checked.`);
        } else if (!sameText(embedded, readFileSync(file, 'utf8'))) {
            problems.push(`${mapFile} ships ${source}, and its text differs from ${CONSOLE_SRC}/${inKit}.`);
        }
    });
    return problems;
}

function sourcemaps(folder: string): string[] {
    if (!existsSync(folder)) return [];
    return readdirSync(folder, { withFileTypes: true }).flatMap((entry) => {
        const path = join(folder, entry.name);
        if (entry.isDirectory()) return sourcemaps(path);
        return entry.isFile() && /\.(?:m|c)?js\.map$/.test(entry.name) ? [path] : [];
    });
}

/** Every kit problem in the given UI bundles (repo-relative bundle folders). */
export function kitProblems(root: string, bundles: string[]): string[] {
    const problems: string[] = [];
    for (const bundle of bundles) {
        problems.push(...kitLinkProblems(root, bundle));
        for (const path of sourcemaps(join(root, bundle, 'dist'))) {
            let map: KitSourceMap;
            try {
                map = JSON.parse(readFileSync(path, 'utf8')) as KitSourceMap;
            } catch {
                continue; // the uibundle engine reports a sourcemap it cannot read
            }
            problems.push(...kitSourceProblems(root, relative(root, path), map));
        }
    }
    return problems;
}
