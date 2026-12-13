#!/usr/bin/env node
// Runs the Apex tests in a scratch org and applies the coverage gate.
//
//   node scripts/ci/apex-tests.ts --org <alias> [--base <git ref>] [--min 90]
//
// Fails when any test fails, or when a changed Apex class or trigger has less than --min
// percent coverage (default 90). With --base, "changed" means changed since the merge base
// with that ref (the pull request's target branch); without it, every class and trigger in
// force-app is held to the gate. Test classes are not gated: they are not covered themselves.

import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { basename, join } from 'node:path';
import { REPO_ROOT, changedFiles, fail, readArgs, sf, stringArg } from '../lib/common.ts';

interface TestRow {
    FullName: string;
    Outcome: string;
    Message?: string | null;
    StackTrace?: string | null;
}

interface CoverageRow {
    name: string;
    coveredPercent: number;
    totalLines: number;
    totalCovered: number;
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
    const source = readFileSync(join(REPO_ROOT, file), 'utf8');
    const beforeClass = source.split(/\bclass\s+\w+/i)[0] ?? '';
    return /@IsTest\b/i.test(beforeClass);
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

    let belowGate = 0;
    if (gated.length === 0) {
        process.stdout.write(`Coverage gate: no ${base ? 'changed ' : ''}Apex classes or triggers to check.\n`);
    } else {
        process.stdout.write(
            `Coverage gate (${minimum}%) on ${gated.length} ${base ? 'changed ' : ''}class(es) and trigger(s):\n`
        );
    }
    for (const file of gated.sort()) {
        const name = basename(file).replace(APEX_FILE, '');
        const row = coverage.get(name);
        const percent = row ? row.coveredPercent : 0;
        const passed = row !== undefined && percent >= minimum;
        if (!passed) {
            belowGate++;
        }
        const detail = row ? `${percent}% (${row.totalCovered}/${row.totalLines} lines)` : 'no coverage reported';
        process.stdout.write(`  ${passed ? 'ok  ' : 'LOW '} ${name}: ${detail}\n`);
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

process.exitCode = main(process.argv.slice(2));
