#!/usr/bin/env node
// Proves the custom Code Analyzer rules work: each fires on the bad samples, on exactly the
// expected lines, and stays silent on the good samples.
//
//   node tools/code-analyzer/test-custom-rules.ts
//
// The samples live in tools/code-analyzer/fixtures/ (never deployed; the main config ignores
// them). This test copies code-analyzer.yml to a temporary file without that ignore, then
// scans only the fixtures with only the custom rules.

import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parse, stringify } from 'yaml';
import {
    CONFIG_FILE,
    CONNECTIONS_RULE,
    REPO_ROOT,
    URGENT_RULE,
    scanEntries,
    describe,
    runCodeAnalyzer,
    type RunResult,
    type Violation
} from './lib.ts';

const FIXTURES = 'tools/code-analyzer/fixtures';
const FACTORY_RULE = 'PW_TestRecordsComeFromTheFactory';
const MARKERS_RULE = 'PW_NoSuppressionMarkers';

/** Expected findings: file (relative to the fixtures folder) to rule to the lines it flags. */
type Expected = Record<string, Record<string, number[]>>;

const EXPECTED_BAD: Expected = {
    'bad/PW_BadInsertTest.cls': { [FACTORY_RULE]: [5, 11, 12, 13, 14, 20] },
    'bad/PW_BadSuppression.cls': { [MARKERS_RULE]: [2, 4] },
    'bad/badSuppression.ts': { [MARKERS_RULE]: [1, 3] },
    'bad/PW_BadCallout.cls': { [CONNECTIONS_RULE]: [3, 3, 4, 5] },
    'bad/PW_BadUrgentSender.cls': { [URGENT_RULE]: [3, 4] },
    'bad/PW_TestDataFactoryLookalikeTest.cls': { [FACTORY_RULE]: [5] }
};

/** With the Email Connectors folder left in, the connections rule must fire there. */
const EXPECTED_CONNECTORS_WHEN_INCLUDED: Expected = {
    'good/email-connectors/PW_GoodEmailProvider.cls': { [CONNECTIONS_RULE]: [4, 4, 5, 6] }
};

/** With the identity folder left in, the urgent-mail rule must fire there. */
const EXPECTED_IDENTITY_WHEN_INCLUDED: Expected = {
    'good/core/identity/PW_GoodIdentityMail.cls': { [URGENT_RULE]: [4] }
};

function writeTestConfig(folder: string): string {
    const config = parse(readFileSync(CONFIG_FILE, 'utf8')) as {
        config_root?: string;
        ignores?: { files?: string[] };
    };
    config.config_root = REPO_ROOT;
    if (config.ignores?.files) {
        config.ignores.files = config.ignores.files.filter((glob) => !glob.startsWith(FIXTURES));
    }
    const path = join(folder, 'code-analyzer.test.yml');
    writeFileSync(path, stringify(config));
    return path;
}

function group(violations: Violation[]): Expected {
    const result: Expected = {};
    for (const v of violations) {
        const file = v.file.startsWith(`${FIXTURES}/`) ? v.file.slice(FIXTURES.length + 1) : v.file;
        result[file] ??= {};
        result[file][v.rule] ??= [];
        result[file][v.rule].push(v.line ?? 0);
    }
    for (const rules of Object.values(result)) {
        for (const lines of Object.values(rules)) {
            lines.sort((a, b) => a - b);
        }
    }
    return result;
}

function sameFindings(actual: Expected, expected: Expected): boolean {
    const normalize = (value: Expected): string =>
        JSON.stringify(
            Object.keys(value)
                .sort()
                .map((file) => [
                    file,
                    Object.keys(value[file])
                        .sort()
                        .map((rule) => [rule, value[file][rule]])
                ])
        );
    return normalize(actual) === normalize(expected);
}

function check(name: string, result: RunResult, expected: Expected): boolean {
    const actual = group(result.violations);
    const passed = result.parsingErrors.length === 0 && sameFindings(actual, expected);
    process.stdout.write(`${passed ? 'PASS' : 'FAIL'}  ${name}\n`);
    if (!passed) {
        process.stdout.write(`  expected: ${JSON.stringify(expected)}\n  actual:   ${JSON.stringify(actual)}\n`);
        if (result.violations.length > 0) {
            process.stdout.write(`${describe(result.violations)}\n`);
        }
        for (const line of result.parsingErrors) {
            process.stdout.write(`  ${line}\n`);
        }
    }
    return passed;
}

export function main(): number {
    const folder = mkdtempSync(join(tmpdir(), 'pw-code-analyzer-'));
    try {
        const config = writeTestConfig(folder);
        const customRules = [FACTORY_RULE, MARKERS_RULE, CONNECTIONS_RULE, URGENT_RULE];
        const results = [
            check(
                'custom rules fire on the bad samples, on exactly the expected lines',
                runCodeAnalyzer({
                    workspace: [`${FIXTURES}/bad`],
                    selectors: customRules,
                    config,
                    jsonPath: join(folder, 'bad.json')
                }),
                EXPECTED_BAD
            ),
            check(
                'custom rules stay silent on the good samples (email-connectors and core/identity left out, as in scan.ts)',
                runCodeAnalyzer({
                    workspace: [`${FIXTURES}/good`],
                    targets: scanEntries(join(REPO_ROOT, FIXTURES, 'good'), ['email-connectors', 'core/identity']),
                    selectors: customRules,
                    config,
                    jsonPath: join(folder, 'good.json')
                }),
                {}
            ),
            check(
                'the connections rule only stays quiet in email-connectors because scan.ts leaves it out',
                runCodeAnalyzer({
                    workspace: [`${FIXTURES}/good`],
                    selectors: [CONNECTIONS_RULE],
                    config,
                    jsonPath: join(folder, 'connectors.json')
                }),
                EXPECTED_CONNECTORS_WHEN_INCLUDED
            ),
            check(
                'the urgent-mail rule only stays quiet in core/identity because scan.ts leaves it out',
                runCodeAnalyzer({
                    workspace: [`${FIXTURES}/good`],
                    selectors: [URGENT_RULE],
                    config,
                    jsonPath: join(folder, 'identity.json')
                }),
                EXPECTED_IDENTITY_WHEN_INCLUDED
            ),
            check(
                'the factory rule is in the main config and runs in a normal Recommended scan',
                runCodeAnalyzer({
                    workspace: [`${FIXTURES}/bad/PW_BadInsertTest.cls`],
                    selectors: ['Recommended:Custom'],
                    config,
                    jsonPath: join(folder, 'recommended.json')
                }),
                { 'bad/PW_BadInsertTest.cls': { [FACTORY_RULE]: [5, 11, 12, 13, 14, 20] } }
            )
        ];
        const failed = results.filter((passed) => !passed).length;
        process.stdout.write(
            failed === 0 ? 'Custom rules: all checks passed.\n' : `Custom rules: ${failed} check(s) failed.\n`
        );
        return failed === 0 ? 0 : 1;
    } finally {
        rmSync(folder, { recursive: true, force: true });
    }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
    process.exitCode = main();
}
