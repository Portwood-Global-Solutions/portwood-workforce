// Checks that a Code Analyzer run really ran every engine, so a scan can never pass because an
// engine was missing, skipped its targets, or failed quietly. Used by scan.ts.
//
// - Every engine in REQUIRED_ENGINES must appear in the log as "Running engine '<name>'".
// - Any Warn or Error line the log writes for an engine fails the scan (a skipped UI bundle, an
//   engine that could not start, a Graph Engine limit or exception).
// - Graph Engine (sfge) must report its summary ("analyzed N path(s) from M entry point(s)").
//   It starts paths only from entry points (@AuraEnabled, @InvocableMethod, @RemoteAction,
//   @NamespaceAccessible, global methods, Visualforce controllers, PageReference methods, and
//   inbound email handlers), so when the Apex has any of those, it must find at least one.
// - Its own log must have no ERROR lines.
// - Every UI bundle must be built (its dist/ folder exists), because the uibundle engine scans
//   the built bundle and skips a bundle with no build. The build must also be newer than every
//   source file: the engine checks each sourcemap against today's sources, so a build made before a
//   merge or a generator run reports dozens of sourcemap problems the code does not have (A46).

import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

export interface SfgeSummary {
    compiledFiles: number | null;
    paths: number;
    entryPoints: number;
    violations: number;
}

/** True when Code Analyzer says no Flow files were targeted, so the flow engine had nothing to scan. */
export function noFlowsTargeted(log: string): boolean {
    return /flow - No Flow files have been targeted/.test(log);
}

/** The engines the log says ran. */
export function enginesThatRan(log: string): Set<string> {
    const ran = new Set<string>();
    for (const match of log.matchAll(/Running engine '([^']+)'/g)) {
        ran.add(match[1]);
    }
    return ran;
}

/** Warn and Error lines the log writes for an engine (not Debug or Info). */
export function engineProblems(log: string, engines: string[]): string[] {
    const names = engines.map((engine) => engine.replace(/[-]/g, '\\-')).join('|');
    const pattern = new RegExp(`\\]\\s+(?:Warn|Error)\\s+(?:${names})\\s+-\\s+`, 'i');
    return log
        .split('\n')
        .filter((line) => pattern.test(line))
        .map((line) => line.trim());
}

/** Reads Graph Engine's summary from the console output; null when it never printed one. */
export function sfgeSummary(output: string): SfgeSummary | null {
    const summaries = [
        ...output.matchAll(/analyzed (\d+) path\(s\) from (\d+) entry point\(s\)\. Detected (\d+) violation\(s\)/g)
    ];
    const last = summaries.at(-1);
    if (!last) {
        return null;
    }
    const compiled = [...output.matchAll(/Compiled (\d+) files/g)].at(-1);
    return {
        compiledFiles: compiled ? Number(compiled[1]) : null,
        paths: Number(last[1]),
        entryPoints: Number(last[2]),
        violations: Number(last[3])
    };
}

/** The Graph Engine log file the Code Analyzer log names, if any. */
export function sfgeLogPath(log: string): string | null {
    const match = /sfge - Invoking SFGE's run command\. Logs being written to (.+\.log)\.?\s*$/m.exec(log);
    return match ? match[1].trim() : null;
}

/** ERROR lines in Graph Engine's own log. */
export function sfgeLogErrors(sfgeLog: string): string[] {
    return sfgeLog
        .split('\n')
        .filter((line) => /^\S+\s+\S+\s+(?:ERROR|FATAL)\s/.test(line))
        .map((line) => line.trim());
}

/** A method (not a property or class) that carries an entry-point annotation, or a global method. */
const ENTRY_POINT = new RegExp(
    [
        String.raw`@(?:AuraEnabled|InvocableMethod|RemoteAction|NamespaceAccessible)\b(?:\([^)]*\))?\s+(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|global|private|protected|static|override|virtual|with sharing|without sharing)\s+)*[\w<>,.\s]+?\s+\w+\s*\(`,
        String.raw`^\s*global\s+(?:(?:static|override|virtual|abstract)\s+)*(?!class\b|interface\b|enum\b|with\b|without\b|inherited\b)[\w<>,.]+\s+\w+\s*\(`
    ].join('|'),
    'im'
);

/** Lists the non-test Apex classes under the given folders that have a Graph Engine entry point. */
export function apexWithEntryPoints(root: string, folders: string[]): string[] {
    return apexFiles(root, folders).filter((file) => {
        const source = readFileSync(join(root, file), 'utf8');
        return !/@IsTest\b/i.test(source) && ENTRY_POINT.test(source);
    });
}

/**
 * Lists the UI bundles (folders with ui-bundle.json) under the given folders, whether each is built,
 * and whether a source file changed after its build (stale).
 */
export function uiBundles(root: string, folders: string[]): { bundle: string; built: boolean; stale: boolean }[] {
    const bundles: { bundle: string; built: boolean; stale: boolean }[] = [];
    walk(root, folders, (path, name) => {
        if (name === 'ui-bundle.json') {
            const bundle = relative(root, join(path, '..'));
            const dist = join(root, bundle, 'dist');
            const built = existsSync(dist);
            const stale = built && newestChange(join(root, bundle, 'src')) > newestChange(dist);
            bundles.push({ bundle, built, stale });
        }
    });
    return bundles.sort((a, b) => a.bundle.localeCompare(b.bundle));
}

/** The latest modification time of any file under a folder (0 when it has none). */
function newestChange(folder: string): number {
    if (!existsSync(folder)) {
        return 0;
    }
    let newest = 0;
    for (const entry of readdirSync(folder, { withFileTypes: true })) {
        const path = join(folder, entry.name);
        const time = entry.isDirectory()
            ? entry.name === 'node_modules'
                ? 0
                : newestChange(path)
            : statSync(path).mtimeMs;
        newest = Math.max(newest, time);
    }
    return newest;
}

function apexFiles(root: string, folders: string[]): string[] {
    const files: string[] = [];
    walk(root, folders, (path) => {
        if (path.endsWith('.cls')) {
            files.push(relative(root, path));
        }
    });
    return files.sort();
}

const SKIPPED_FOLDERS = new Set(['node_modules', 'dist', '.sfdx', '.sf']);

function walk(root: string, folders: string[], visit: (path: string, name: string) => void): void {
    const visitFolder = (folder: string): void => {
        if (!existsSync(folder)) {
            return;
        }
        for (const entry of readdirSync(folder, { withFileTypes: true })) {
            const path = join(folder, entry.name);
            if (entry.isDirectory()) {
                if (!SKIPPED_FOLDERS.has(entry.name)) {
                    visitFolder(path);
                }
            } else {
                visit(path, entry.name);
            }
        }
    };
    for (const folder of folders) {
        visitFolder(join(root, folder));
    }
}
