// Writes generated files, or with --check reports any drift. The generator owns its output folders,
// so a file there that it no longer produces is stale and is removed, except the files another
// generator writes into the same folder (passed as `othersOwn`).

import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';

export interface SyncResult {
    written: string[];
    removed: string[];
    unchanged: number;
}

function listFiles(root: string, dir: string): string[] {
    const full = join(root, dir);
    if (!existsSync(full)) {
        return [];
    }
    return readdirSync(full, { withFileTypes: true }).flatMap((entry) => {
        const path = `${dir}/${entry.name}`;
        return entry.isDirectory() ? listFiles(root, path) : [path];
    });
}

/**
 * Brings the repository in line with `files`. In check mode nothing is written; the result lists
 * what would change.
 */
export function sync(
    root: string,
    files: Map<string, string>,
    ownedDirs: string[],
    check: boolean,
    othersOwn: ReadonlySet<string> = new Set()
): SyncResult {
    const result: SyncResult = { written: [], removed: [], unchanged: 0 };
    for (const [path, content] of [...files].sort(([a], [b]) => a.localeCompare(b))) {
        const full = join(root, path);
        const current = existsSync(full) ? readFileSync(full, 'utf8') : undefined;
        if (current === content) {
            result.unchanged += 1;
            continue;
        }
        result.written.push(path);
        if (!check) {
            mkdirSync(dirname(full), { recursive: true });
            writeFileSync(full, content);
        }
    }
    for (const dir of ownedDirs) {
        for (const path of listFiles(root, dir)) {
            if (!files.has(path) && !othersOwn.has(path)) {
                result.removed.push(path);
                if (!check) {
                    rmSync(join(root, path));
                }
            }
        }
    }
    return result;
}
