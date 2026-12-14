#!/usr/bin/env node
// Runs Code Analyzer the way CI does and fails on any finding.
//
//   node tools/code-analyzer/scan.ts                 scan the whole repo
//   node tools/code-analyzer/scan.ts --out <folder>  where to write the reports (default: reports/code-analyzer,
//                                                    which git ignores)
//
// Build every UI bundle first (npm run build in the bundle): the uibundle engine scans the built bundle.
//
// Two passes, both with code-analyzer.yml, each writing JSON, HTML, and CSV reports:
//   1. Every engine through MAIN_SELECTORS (lib.ts), on the whole repo: the AppExchange security
//      review bar (CLAUDE.md standing rule 9).
//   2. The no-connections rule on every path except force-app/email-connectors, the one
//      package allowed to reach the network. Regex rules cannot be limited to a folder in the
//      config, so this pass picks its targets.
//   3. The urgent-mail rule on every path except force-app/core/identity and Messaging's sends
//      service and its tests (URGENT_SENDERS in lib.ts): only PortalIdentity sends urgent mail.
// A scan fails when any pass reports a violation; when Code Analyzer says it could not parse a
// file (it skips such a file and still reports zero, so a skipped file never passes); when an
// engine did not run, warned, or failed (engine-checks.ts); when Graph Engine printed no summary or
// found no entry point in Apex that has one; when a UI bundle has no build; or when a bundle ships
// Console kit files that are not the Console's own, unchanged (kit-check.ts).

import { existsSync, mkdirSync, readFileSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
    CONFIG_FILE,
    CONNECTIONS_RULE,
    CONNECTORS_DIR,
    FIXTURES_DIR,
    MAIN_SELECTORS,
    REPO_ROOT,
    REPORTS_DIR,
    REQUIRED_ENGINES,
    URGENT_RULE,
    URGENT_SENDERS,
    scanEntries,
    describe,
    runCodeAnalyzer,
    type RunResult
} from './lib.ts';
import {
    apexWithEntryPoints,
    engineProblems,
    enginesThatRan,
    noFlowsTargeted,
    sfgeLogErrors,
    sfgeLogPath,
    sfgeSummary,
    uiBundles
} from './engine-checks.ts';
import { kitProblems } from './kit-check.ts';

/** Package folders the engine checks look in. */
const PACKAGE_FOLDERS = ['force-app'];

function readOutFolder(argv: string[]): string {
    const index = argv.indexOf('--out');
    return resolve(REPO_ROOT, index >= 0 && argv[index + 1] ? argv[index + 1] : REPORTS_DIR);
}

function report(name: string, result: RunResult): number {
    let problems = 0;
    if (result.violations.length > 0) {
        process.stdout.write(`\n${name}: ${result.violations.length} violation(s)\n${describe(result.violations)}\n`);
        problems += result.violations.length;
    }
    if (result.parsingErrors.length > 0) {
        process.stdout.write(
            `\n${name}: Code Analyzer could not parse ${result.parsingErrors.length} file(s); a skipped file never counts as zero.\n` +
                result.parsingErrors.map((line) => `  ${line}`).join('\n') +
                '\n'
        );
        problems += result.parsingErrors.length;
    }
    if (result.exitCode !== 0 && problems === 0) {
        process.stdout.write(`\n${name}: Code Analyzer exited with ${result.exitCode}.\n${result.output}\n`);
        problems += 1;
    }
    if (problems === 0) {
        process.stdout.write(`${name}: 0 violations.\n`);
    }
    return problems;
}

/** Proves every engine really ran: see engine-checks.ts. Returns the number of problems. */
function checkEngines(result: RunResult): number {
    const problems: string[] = [];
    const ran = enginesThatRan(result.log);
    for (const engine of REQUIRED_ENGINES) {
        if (engine === 'flow' && !ran.has(engine) && noFlowsTargeted(result.log)) {
            process.stdout.write('Flow engine: no Flow files in the repository yet, so it had nothing to scan.\n');
            continue;
        }
        if (!ran.has(engine)) {
            problems.push(
                `Engine ${engine} did not run. Install what it needs (Java 11+, Python 3.10+) and check the log.`
            );
        }
    }
    problems.push(...engineProblems(result.log, REQUIRED_ENGINES));

    const sfge = sfgeSummary(result.output);
    const withEntryPoints = apexWithEntryPoints(REPO_ROOT, PACKAGE_FOLDERS);
    if (sfge === null) {
        problems.push('Graph Engine (sfge) printed no summary, so it did not finish its path analysis.');
    } else {
        process.stdout.write(
            `Graph Engine: compiled ${sfge.compiledFiles ?? '?'} Apex file(s); analyzed ${sfge.paths} path(s) from ` +
                `${sfge.entryPoints} entry point(s); ${sfge.violations} violation(s).\n`
        );
        if (withEntryPoints.length > 0 && sfge.entryPoints === 0) {
            problems.push(
                `Graph Engine found no entry point, but these classes have one: ${withEntryPoints.join(', ')}`
            );
        }
        if (withEntryPoints.length === 0) {
            process.stdout.write(
                'Graph Engine: no Apex yet has an entry point it starts paths from (@AuraEnabled, @InvocableMethod, ' +
                    '@RemoteAction, @NamespaceAccessible, global, Visualforce controllers, inbound email handlers).\n'
            );
        }
    }
    const sfgeLog = sfgeLogPath(result.log);
    if (sfgeLog && existsSync(sfgeLog)) {
        problems.push(...sfgeLogErrors(readFileSync(sfgeLog, 'utf8')).map((line) => `Graph Engine log: ${line}`));
    }

    const bundles = uiBundles(REPO_ROOT, PACKAGE_FOLDERS);
    for (const { bundle } of bundles.filter((entry) => !entry.built)) {
        problems.push(`UI bundle ${bundle} has no build to scan. Run npm run build in it first.`);
    }
    for (const { bundle } of bundles.filter((entry) => entry.stale)) {
        problems.push(
            `UI bundle ${bundle} was built before its sources last changed, so its uibundle findings compare ` +
                'an old build with new sources. Run npm run build in it, then scan again.'
        );
    }
    if (bundles.length > 0) {
        process.stdout.write(`UI bundles scanned: ${bundles.map((entry) => entry.bundle).join(', ')}\n`);
    }
    // The uibundle engine skips the Console kit the portal links in; this check covers it (kit-check.ts).
    problems.push(
        ...kitProblems(
            REPO_ROOT,
            bundles.map((entry) => entry.bundle)
        )
    );

    if (problems.length > 0) {
        process.stdout.write(
            `\nEngine checks: ${problems.length} problem(s)\n${problems.map((p) => `  ${p}`).join('\n')}\n`
        );
    } else {
        process.stdout.write(`Engine checks: all ${REQUIRED_ENGINES.length} engines ran clean.\n`);
    }
    return problems.length;
}

export function main(argv: string[]): number {
    const outFolder = readOutFolder(argv);
    mkdirSync(outFolder, { recursive: true });
    const outputs = [
        'main.json',
        'main.html',
        'main.csv',
        'connections.json',
        'connections.html',
        'connections.csv',
        'urgent.json',
        'urgent.html',
        'urgent.csv'
    ].map((name) => join(outFolder, `code-analyzer-${name}`));
    for (const output of outputs) {
        rmSync(output, { force: true });
    }

    const workspace = scanEntries(REPO_ROOT, [FIXTURES_DIR]);
    const connectionTargets = scanEntries(REPO_ROOT, [FIXTURES_DIR, CONNECTORS_DIR]);
    const urgentTargets = scanEntries(REPO_ROOT, [FIXTURES_DIR, ...URGENT_SENDERS]);
    process.stdout.write(`Code Analyzer, main pass: ${MAIN_SELECTORS.join(', ')}\n`);
    const mainPass = runCodeAnalyzer({
        workspace,
        selectors: MAIN_SELECTORS,
        config: CONFIG_FILE,
        jsonPath: outputs[0],
        extraOutputs: [outputs[1], outputs[2]]
    });

    process.stdout.write(`Code Analyzer, ${CONNECTIONS_RULE} on everything except ${CONNECTORS_DIR}\n`);
    const connectionsPass = runCodeAnalyzer({
        workspace,
        targets: connectionTargets,
        selectors: [CONNECTIONS_RULE],
        config: CONFIG_FILE,
        jsonPath: outputs[3],
        extraOutputs: [outputs[4], outputs[5]]
    });

    process.stdout.write(`Code Analyzer, ${URGENT_RULE} on everything except ${URGENT_SENDERS.join(', ')}\n`);
    const urgentPass = runCodeAnalyzer({
        workspace,
        targets: urgentTargets,
        selectors: [URGENT_RULE],
        config: CONFIG_FILE,
        jsonPath: outputs[6],
        extraOutputs: [outputs[7], outputs[8]]
    });

    const problems =
        report('Main pass', mainPass) +
        checkEngines(mainPass) +
        report('Connections pass', connectionsPass) +
        report('Urgent mail pass', urgentPass);
    process.stdout.write(`Reports: ${outFolder}\n`);
    process.stdout.write(
        problems === 0
            ? 'Code Analyzer: zero.\n'
            : `Code Analyzer: ${problems} problem(s). Fix the code; never suppress (CLAUDE.md standing rule 9).\n`
    );
    return problems === 0 ? 0 : 1;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
    process.exitCode = main(process.argv.slice(2));
}
