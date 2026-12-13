#!/usr/bin/env node
// Runs the Apex tests in a scratch org and applies the coverage gate.
//
//   node scripts/ci/apex-tests.ts --org <alias> [--base <git ref>] [--min 90]
//
// Fails when any test fails, or when a changed Apex class or trigger has less than --min
// percent coverage (default 90). With --base, "changed" means changed since the merge base
// with that ref (the pull request's target branch); without it, every class and trigger in
// force-app is held to the gate. Test classes (@IsTest on the class declaration, read with comments
// and strings removed) are not gated: they are not covered themselves. A class with no line to cover
// (an interface, an enum, a DTO of plain fields and { get; set; } properties) passes: the platform
// reports it as 0 of 0 lines, or not at all. The pure rules live in apex-coverage.ts, tested by
// apex-coverage.test.ts.

import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { basename, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { REPO_ROOT, changedFiles, fail, readArgs, sf, stringArg } from '../lib/common.ts';
import { hasCoverableLines, isTestSource, judge } from './apex-coverage.ts';
import type { CoverageRow } from './apex-coverage.ts';

interface TestRow {
    FullName: string;
    Outcome: string;
    Message?: string | null;
    StackTrace?: string | null;
}

interface TestRunResult {
    summary: { outcome: string; testsRan: number; passing: number; failing: number; testRunCoverage?: string };
    tests: TestRow[];
    coverage?: { coverage?: CoverageRow[] };
}

const APEX_FILE = /\.(cls|trigger)$/;

function listApexFiles(folder: string): string[] {
    if (!existsSync(folder)) {
        return [];
    }
    const files: string[] = [];
    for (const entry of readdirSync(folder, { withFileTypes: true })) {
        const path = join(folder, entry.name);
        if (entry.isDirectory() && entry.name !== 'node_modules') {
            files.push(...listApexFiles(path));
        } else if (APEX_FILE.test(entry.name)) {
            files.push(path.slice(REPO_ROOT.length + 1));
        }
    }
    return files;
}

function isTestClass(file: string): boolean {
    return isTestSource(file, readFileSync(join(REPO_ROOT, file), 'utf8'));
}

interface AggregateRow {
    ApexClassOrTrigger?: { Name?: string };
    NumLinesCovered?: number;
    NumLinesUncovered?: number;
}

/** Org-wide coverage rows for classes the test run did not report, so a class with lines is never missed. */
function aggregateCoverage(org: string, names: string[]): Map<string, CoverageRow> {
    const rows = new Map<string, CoverageRow>();
    for (let i = 0; i < names.length; i += 200) {
        const list = names
            .slice(i, i + 200)
            .map((name) => `'${name}'`)
            .join(',');
        const query = sf<{ records?: AggregateRow[] }>([
            'data',
            'query',
            '--use-tooling-api',
            '--target-org',
            org,
            '--query',
            `SELECT ApexClassOrTrigger.Name, NumLinesCovered, NumLinesUncovered FROM ApexCodeCoverageAggregate WHERE ApexClassOrTrigger.Name IN (${list})`
        ]);
        for (const record of query.result?.records ?? []) {
            const name = record.ApexClassOrTrigger?.Name;
            if (!name) {
                continue;
            }
            const covered = record.NumLinesCovered ?? 0;
            const total = covered + (record.NumLinesUncovered ?? 0);
            rows.set(name, {
                name,
                totalCovered: covered,
                totalLines: total,
                coveredPercent: total === 0 ? 0 : Math.floor((covered * 100) / total)
            });
        }
    }
    return rows;
}

export function main(argv: string[]): number {
    const args = readArgs(argv);
    const org =
        stringArg(args, 'org') ?? fail('Usage: node scripts/ci/apex-tests.ts --org <alias> [--base <ref>] [--min 90]');
    const base = stringArg(args, 'base');
    const minimum = Number(stringArg(args, 'min', '90'));

    process.stdout.write(`Running local Apex tests in ${org}...\n`);
    const run = sf<TestRunResult>([
        'apex',
        'run',
        'test',
        '--target-org',
        org,
        '--test-level',
        'RunLocalTests',
        '--code-coverage',
        '--wait',
        '90'
    ]);
    if (!run.result?.summary) {
        return fail(`The Apex test run did not finish: ${run.message}`);
    }
    const { summary, tests } = run.result;
    process.stdout.write(
        `Tests: ${summary.testsRan} ran, ${summary.passing} passed, ${summary.failing} failed. Run coverage: ${summary.testRunCoverage ?? 'n/a'}\n`
    );
    const failures = tests.filter((test) => test.Outcome !== 'Pass');
    for (const test of failures) {
        process.stdout.write(`  FAIL ${test.FullName}: ${test.Message ?? ''}\n    ${test.StackTrace ?? ''}\n`);
    }

    const candidates = base
        ? changedFiles(base).filter((file) => file.startsWith('force-app/') && APEX_FILE.test(file))
        : listApexFiles(join(REPO_ROOT, 'force-app'));
    const gated = candidates.filter((file) => existsSync(join(REPO_ROOT, file)) && !isTestClass(file));
    const coverage = new Map((run.result.coverage?.coverage ?? []).map((row) => [row.name, row]));
    const unreported = gated.map((file) => basename(file).replace(APEX_FILE, '')).filter((name) => !coverage.has(name));
    for (const [name, row] of aggregateCoverage(org, unreported)) {
        coverage.set(name, row);
    }

    let belowGate = 0;
    if (gated.length === 0) {
        process.stdout.write(`Coverage gate: no ${base ? 'changed ' : ''}Apex classes or triggers to check.\n`);
    } else {
        process.stdout.write(
            `Coverage gate (${minimum}%) on ${gated.length} ${base ? 'changed ' : ''}class(es) and trigger(s):\n`
        );
    }
    let noLines = 0;
    for (const file of gated.sort()) {
        const name = basename(file).replace(APEX_FILE, '');
        const coverable = hasCoverableLines(file, readFileSync(join(REPO_ROOT, file), 'utf8'));
        const verdict = judge(coverage.get(name), coverable, minimum);
        if (!verdict.passed) {
            belowGate++;
        } else if (verdict.detail.startsWith('no lines')) {
            noLines++;
        }
        process.stdout.write(`  ${verdict.passed ? 'ok  ' : 'LOW '} ${name}: ${verdict.detail}\n`);
    }
    if (gated.length > 0) {
        process.stdout.write(
            `Coverage gate: ${gated.length - belowGate - noLines} at or above ${minimum}%, ${noLines} with no lines to cover, ${belowGate} below.\n`
        );
    }

    if (failures.length > 0 || belowGate > 0) {
        process.stdout.write(
            `\nApex tests: ${failures.length} failing test(s), ${belowGate} class(es) below ${minimum}%.\n`
        );
        return 1;
    }
    process.stdout.write('\nApex tests passed and every gated class meets the coverage gate.\n');
    return 0;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
    process.exitCode = main(process.argv.slice(2));
}
