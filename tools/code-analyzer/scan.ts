#!/usr/bin/env node
// Runs Code Analyzer the way CI does and fails on any finding.
//
//   node tools/code-analyzer/scan.ts                 scan the whole repo
//   node tools/code-analyzer/scan.ts --out <folder>  where to write the reports (default: the repo root,
//                                                    as code-analyzer-*.json and .html, which git ignores)
//
// Two passes, both with code-analyzer.yml:
//   1. Every engine through MAIN_SELECTORS (lib.ts), on the whole repo.
//   2. The no-connections rule on every path except force-app/email-connectors, the one
//      package allowed to reach the network. Regex rules cannot be limited to a folder in the
//      config, so this pass picks its targets.
// A scan fails when either pass reports a violation, or when Code Analyzer says it could not
// parse a file: it skips such a file and still reports zero, so a skipped file never passes.

import { mkdirSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
    CONFIG_FILE,
    CONNECTIONS_RULE,
    CONNECTORS_DIR,
    FIXTURES_DIR,
    MAIN_SELECTORS,
    REPO_ROOT,
    scanEntries,
    describe,
    runCodeAnalyzer,
    type RunResult
} from './lib.ts';

function readOutFolder(argv: string[]): string {
    const index = argv.indexOf('--out');
    return resolve(REPO_ROOT, index >= 0 && argv[index + 1] ? argv[index + 1] : '.');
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

export function main(argv: string[]): number {
    const outFolder = readOutFolder(argv);
    mkdirSync(outFolder, { recursive: true });
    const outputs = ['main.json', 'main.html', 'connections.json', 'connections.html'].map((name) =>
        join(outFolder, `code-analyzer-${name}`)
    );
    for (const output of outputs) {
        rmSync(output, { force: true });
    }

    const workspace = scanEntries(REPO_ROOT, [FIXTURES_DIR]);
    const connectionTargets = scanEntries(REPO_ROOT, [FIXTURES_DIR, CONNECTORS_DIR]);
    process.stdout.write(`Code Analyzer, main pass: ${MAIN_SELECTORS.join(', ')}\n`);
    const mainPass = runCodeAnalyzer({
        workspace,
        selectors: MAIN_SELECTORS,
        config: CONFIG_FILE,
        jsonPath: outputs[0],
        extraOutputs: [outputs[1]]
    });

    process.stdout.write(`Code Analyzer, ${CONNECTIONS_RULE} on everything except ${CONNECTORS_DIR}\n`);
    const connectionsPass = runCodeAnalyzer({
        workspace,
        targets: connectionTargets,
        selectors: [CONNECTIONS_RULE],
        config: CONFIG_FILE,
        jsonPath: outputs[2],
        extraOutputs: [outputs[3]]
    });

    const problems = report('Main pass', mainPass) + report('Connections pass', connectionsPass);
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
