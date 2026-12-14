// Shared helpers for running Code Analyzer the way CI does. Used by scan.ts and
// test-custom-rules.ts. Runs with plain `node` (Node 22.18 or later strips the types).

import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const REPO_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
export const CONFIG_FILE = join(REPO_ROOT, 'code-analyzer.yml');

/**
 * Rule selectors for the main pass: every engine, at default severities, held to the AppExchange
 * security review bar (CLAUDE.md standing rule 9). The selectors are OR-ed.
 *
 * JavaScript is checked by ESLint with the LWC rules, not by PMD's whole JavaScript set (approved
 * by the maintainer, 2026-12-14): PMD's JavaScript parser reads LWC class fields and `this.x =`
 * as globals (GlobalVariable). PMD's JavaScript rules that carry the Recommended, Security or
 * AppExchange tags, such as AvoidLwcBubblesComposedTrue, still run through those selectors, and
 * every other PMD language keeps its full rule set.
 *
 * `cpd`, `sfge`, `flow`, `retire-js`, and `uibundle` select every rule of those engines, and the
 * four `pmd:<language>` selectors every PMD rule for Apex, Visualforce, XML, and HTML. ESLint and regex are
 * selected through their Recommended, Security, and AppExchange tags, because ESLint's full rule
 * list contains rules that contradict each other, and the full regex list includes the
 * connections and urgent-mail rules, which run in their own passes with their allowed folders
 * left out.
 */
export const MAIN_SELECTORS = [
    'Recommended',
    'Security',
    'AppExchange',
    'pmd:Apex',
    'pmd:Visualforce',
    'pmd:XML',
    'pmd:HTML',
    'cpd',
    'sfge',
    'flow',
    'retire-js',
    'uibundle'
];

/** Engines the main pass must actually run; a scan where one of them did not run fails. */
export const REQUIRED_ENGINES = ['pmd', 'cpd', 'sfge', 'flow', 'eslint', 'retire-js', 'regex', 'uibundle'];

/** Where scan.ts writes its reports by default (git ignores /reports/code-analyzer/). */
export const REPORTS_DIR = 'reports/code-analyzer';

/** The rule that keeps network access inside the Email Connectors package. */
export const CONNECTIONS_RULE = 'PW_NoCalloutsOutsideEmailConnectors';

/** The only folder where the connections rule does not run. */
export const CONNECTORS_DIR = 'force-app/email-connectors';

/** The rule that keeps urgent mail (sendUrgent) inside PortalIdentity. */
export const URGENT_RULE = 'PW_UrgentMailOnlyFromIdentity';

/**
 * Where the urgent-mail rule does not run: PortalIdentity, and Messaging's sends service with the
 * tests that call sendUrgent to prove it.
 */
export const URGENT_SENDERS = [
    'force-app/core/identity',
    'force-app/core/messaging/classes/PW_MessagingSendsService.cls',
    'force-app/core/messaging/classes/PW_MessagingSendsServiceTest.cls',
    'force-app/core/messaging/classes/PW_MessagingSendsHiddenLinksTest.cls'
];

/** Root entries never scanned (local state and dependencies). */
const SKIPPED_ROOT_ENTRIES = new Set([
    '.git',
    '.sf',
    '.sfdx',
    '.worktrees',
    'node_modules',
    'coverage',
    'dist',
    'playwright-report',
    'test-results',
    'reports'
]);

/** Reports a scan writes at the repo root (git ignores them). */
const REPORT_FILE = /^code-analyzer-.*\.(?:json|html|csv|xml|sarif)$/;

export interface Violation {
    rule: string;
    engine: string;
    severity: number;
    file: string;
    line: number | null;
    message: string;
}

export interface RunResult {
    violations: Violation[];
    parsingErrors: string[];
    exitCode: number;
    /** Console output (progress messages included). */
    output: string;
    /** The Code Analyzer log file's text, or '' when it names none. */
    log: string;
}

interface RawLocation {
    file?: string;
    startLine?: number;
}

interface RawViolation {
    rule: string;
    engine: string;
    severity: number;
    message: string;
    primaryLocationIndex?: number;
    locations?: RawLocation[];
}

/** Rule samples: deliberately bad code, scanned only by test-custom-rules.ts. */
export const FIXTURES_DIR = 'tools/code-analyzer/fixtures';

/**
 * Lists every root entry and package folder except the given folders, so a scan can leave a
 * folder out entirely. (sfge builds its graph from the whole workspace and does not apply the
 * config's ignores, so the fixtures must stay out of the workspace, not only out of the results.)
 * @param root the folder to list (the repo root, or a fixture folder in the rule test)
 * @param excluded folders to leave out, relative to root
 */
export function scanEntries(root: string, excluded: string[]): string[] {
    const excludedPaths = excluded.map((folder) => resolve(root, folder));
    const entries: string[] = [];
    const visit = (folder: string): void => {
        for (const entry of readdirSync(folder, { withFileTypes: true })) {
            const path = join(folder, entry.name);
            const skippedAtRoot =
                folder === root && (SKIPPED_ROOT_ENTRIES.has(entry.name) || REPORT_FILE.test(entry.name));
            if (skippedAtRoot || excludedPaths.includes(path)) {
                continue;
            }
            if (entry.isDirectory() && excludedPaths.some((excludedPath) => excludedPath.startsWith(path + '/'))) {
                visit(path);
            } else {
                entries.push(relative(REPO_ROOT, path) || '.');
            }
        }
    };
    visit(root);
    return entries.sort();
}

/**
 * Runs `sf code-analyzer run` and reads its JSON results.
 * @param options workspace, optional targets, rule selectors, config file, and the JSON output path
 */
export function runCodeAnalyzer(options: {
    workspace: string[];
    targets?: string[];
    selectors: string[];
    config: string;
    jsonPath: string;
    extraOutputs?: string[];
}): RunResult {
    const args = ['code-analyzer', 'run', '--config-file', options.config];
    for (const workspace of options.workspace) {
        args.push('--workspace', workspace);
    }
    for (const target of options.targets ?? []) {
        args.push('--target', target);
    }
    for (const selector of options.selectors) {
        args.push('--rule-selector', selector);
    }
    for (const output of [options.jsonPath, ...(options.extraOutputs ?? [])]) {
        args.push('--output-file', output);
    }
    const run = spawnSync('sf', args, {
        cwd: REPO_ROOT,
        encoding: 'utf8',
        maxBuffer: 256 * 1024 * 1024,
        env: { ...process.env, SF_DISABLE_AUTOUPDATE: 'true', FORCE_COLOR: '0' }
    });
    if (run.error) {
        throw run.error;
    }
    const output = `${run.stdout ?? ''}\n${run.stderr ?? ''}`;
    const logText = readLogFile(output);
    if (!existsSync(options.jsonPath)) {
        throw new Error(`Code Analyzer wrote no results (exit ${run.status}).\n${output}`);
    }
    const raw = JSON.parse(readFileSync(options.jsonPath, 'utf8')) as { violations: RawViolation[] };
    const fromLog = findParsingErrors(logText);
    return {
        violations: raw.violations.map(toViolation),
        // The log has each error on one line; the console wraps long lines, so it is the fallback.
        parsingErrors: fromLog.length > 0 ? fromLog : findParsingErrors(output),
        exitCode: run.status ?? 1,
        output,
        log: logText
    };
}

/**
 * Code Analyzer skips a file it cannot parse and still counts zero for it. The only trace is a
 * "Parsing error" line in its console output and its log file, so a scan treats that as a failure.
 */
export function findParsingErrors(text: string): string[] {
    const lines = text.split('\n').map((line) => line.replace(/^\s*›\s*/, '').trim());
    return [...new Set(lines.filter((line) => /parsing error/i.test(line)))];
}

/** Reads the log file Code Analyzer names at the end of its output, if any. */
export function readLogFile(output: string): string {
    const match = /log information written to:\s*\n?\s*(\S+\.log)/i.exec(output);
    if (!match || !existsSync(match[1])) {
        return '';
    }
    return readFileSync(match[1], 'utf8');
}

function toViolation(raw: RawViolation): Violation {
    const location = raw.locations?.[raw.primaryLocationIndex ?? 0] ?? {};
    return {
        rule: raw.rule,
        engine: raw.engine,
        severity: raw.severity,
        file: location.file ? relative(REPO_ROOT, resolve(REPO_ROOT, location.file)) : '',
        line: location.startLine ?? null,
        message: raw.message
    };
}

/** Formats violations one per line for the console. */
export function describe(violations: Violation[]): string {
    return violations
        .map((v) => `  ${v.engine}:${v.rule} (severity ${v.severity}) ${v.file}:${v.line ?? '-'}  ${v.message}`)
        .join('\n');
}
