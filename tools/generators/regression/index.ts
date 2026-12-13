#!/usr/bin/env node
// Writes a regression spec skeleton for every task card (CLAUDE.md standing rule 13).
//
//   node tools/generators/regression/index.ts           write the specs that are missing
//   node tools/generators/regression/index.ts --check   write nothing; fail on any problem below
//
// Each card in score/tasks names its specs as test_plan.regression.api and .ui
// (tests/regression/{api,ui}/<module>/<CARD-ID>.spec.ts). A skeleton holds one test.fixme per
// @card:<ID> scenario in score/acceptance, titled "<scenario name> @card:<ID>", with the scenario's
// steps as comments. Playwright reports a fixme as skipped by design; the card's builder turns each
// into a real test. The generator only writes files that do not exist, so it never overwrites a
// spec a builder has changed.
//
// Problems (both modes report them; each fails the run):
//   - a spec a card names does not exist (--check only; without --check it is written),
//   - a scenario tagged @card:<ID> has no test with the same title in that card's spec,
//   - a card marked `status: done` still has a test.fixme or test.skip in its specs,
//   - a spec under tests/regression/{api,ui}/ that no card names.
// See tests/regression/README.md.

import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import { format, resolveConfig } from 'prettier';
import { loadCards } from '../contracts/lib/tasks.ts';
import {
    missingSnippet,
    notRunCount,
    parseFeature,
    planSpecs,
    renderSkeleton,
    testTitle,
    testTitles,
    type Scenario,
    type SpecCard
} from './lib.ts';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const ACCEPTANCE = join(ROOT, 'score', 'acceptance');
const REGRESSION = join(ROOT, 'tests', 'regression');

function loadScenarios(): Scenario[] {
    if (!existsSync(ACCEPTANCE)) {
        return [];
    }
    return readdirSync(ACCEPTANCE)
        .filter((name) => name.endsWith('.feature'))
        .sort()
        .flatMap((name) => parseFeature(readFileSync(join(ACCEPTANCE, name), 'utf8'), `score/acceptance/${name}`));
}

/** Every *.spec.ts under tests/regression/api and tests/regression/ui, repo-relative. */
function specsOnDisk(): string[] {
    const found: string[] = [];
    const walk = (dir: string): void => {
        if (!existsSync(dir)) {
            return;
        }
        for (const entry of readdirSync(dir, { withFileTypes: true })) {
            const full = join(dir, entry.name);
            if (entry.isDirectory()) {
                walk(full);
            } else if (entry.name.endsWith('.spec.ts')) {
                found.push(relative(ROOT, full).split('\\').join('/'));
            }
        }
    };
    walk(join(REGRESSION, 'api'));
    walk(join(REGRESSION, 'ui'));
    return found.sort();
}

async function formatted(path: string, text: string): Promise<string> {
    const config = (await resolveConfig(join(ROOT, path))) ?? {};
    return format(text, { ...config, filepath: join(ROOT, path) });
}

async function main(argv: string[]): Promise<number> {
    const check = argv.includes('--check');
    const cardSet = loadCards(ROOT);
    const cards: SpecCard[] = cardSet.cards.map((card) => ({
        id: card.id,
        title: card.title,
        status: card.status,
        ui: card.test_plan.regression.ui,
        api: card.test_plan.regression.api
    }));
    const specs = planSpecs(cards, loadScenarios());
    const problems: string[] = [];
    let written = 0;
    let fixmes = 0;

    for (const spec of specs) {
        const full = join(ROOT, spec.path);
        if (!existsSync(full)) {
            if (check) {
                problems.push(
                    `${spec.path}: missing; run node tools/generators/regression/index.ts to write its skeleton`
                );
                continue;
            }
            mkdirSync(dirname(full), { recursive: true });
            writeFileSync(full, await formatted(spec.path, renderSkeleton(spec)));
            written += 1;
        }
        const source = readFileSync(full, 'utf8');
        const titles = new Set(testTitles(source));
        for (const scenario of spec.scenarios) {
            if (!titles.has(testTitle(scenario, spec.card.id))) {
                problems.push(
                    `${spec.path}: no test titled "${testTitle(scenario, spec.card.id)}" ` +
                        `(${scenario.feature}:${scenario.line}). Add:\n${missingSnippet(scenario, spec.card.id, spec.kind)}`
                );
            }
        }
        const notRun = notRunCount(source);
        fixmes += notRun;
        if (spec.card.status === 'done' && notRun > 0) {
            problems.push(
                `${spec.path}: ${spec.card.id} is marked status: done but ${notRun} test(s) are still fixme or skip`
            );
        }
    }

    const named = new Set(specs.map((spec) => spec.path));
    for (const path of specsOnDisk()) {
        if (!named.has(path)) {
            problems.push(`${path}: no card names this spec in test_plan.regression`);
        }
    }

    for (const problem of problems) {
        process.stderr.write(`${problem}\n`);
    }
    const done = cards.filter((card) => card.status === 'done').length;
    process.stdout.write(
        `Regression specs: ${specs.length} for ${cards.length} cards (${done} done), ` +
            `${written} written, ${fixmes} fixme or skip. ` +
            (problems.length === 0 ? 'No problems.\n' : `${problems.length} problems.\n`)
    );
    return problems.length === 0 ? 0 : 1;
}

process.exitCode = await main(process.argv.slice(2));
