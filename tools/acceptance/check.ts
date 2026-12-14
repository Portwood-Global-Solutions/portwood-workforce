#!/usr/bin/env node
// Checks the acceptance scenarios in score/acceptance against the task cards in score/tasks.
//
//   node tools/acceptance/check.ts                    # every module
//   node tools/acceptance/check.ts --modules asg,hrs  # only the cards and features of these modules
//
// Fails (exit 1) when:
//   - a card's acceptance scenario name has no scenario in its feature file,
//   - a scenario has no @card: tag,
//   - a @card: tag names a card that does not exist,
//   - a scenario a card names is not tagged with that card,
//   - a feature file repeats a scenario name,
//   - a Console link is not {{org}}/app/c__PW_Console#/<route> (/lightning/n/PW_Console and
//     /lightning/app/c__PW_Console show Lightning's "no navigation items" page, not the Console).
// Conventions are in score/acceptance/README.md.

import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parse } from 'yaml';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const TASKS_DIR = join(ROOT, 'score', 'tasks');
const ACCEPTANCE_DIR = join(ROOT, 'score', 'acceptance');

/** Console links that do not open the UI bundle; the only shape that does is {{org}}/app/c__PW_Console#/. */
const WRONG_CONSOLE_LINK = /\/lightning\/(?:n\/PW_Console|app\/c__PW_Console)/;

interface Card {
    id: string;
    module: string;
    feature: string;
    scenarios: string[];
}

interface Scenario {
    name: string;
    line: number;
    tags: string[];
}

interface CardFile {
    module?: string;
    cards?: Array<{
        id?: string;
        acceptance?: { feature?: string; scenarios?: string[] };
    }>;
}

function parseArgs(argv: string[]): Set<string> | undefined {
    const index = argv.indexOf('--modules');
    if (index === -1) {
        return undefined;
    }
    const value = argv[index + 1] ?? '';
    const modules = value
        .split(',')
        .map((item) => item.trim().toLowerCase())
        .filter((item) => item.length > 0);
    if (modules.length === 0) {
        throw new Error('--modules needs a comma-separated list, for example --modules asg,hrs');
    }
    return new Set(modules);
}

function loadCards(): Card[] {
    const cards: Card[] = [];
    const files = readdirSync(TASKS_DIR)
        .filter((name) => name.endsWith('.yaml'))
        .sort();
    for (const file of files) {
        const doc = parse(readFileSync(join(TASKS_DIR, file), 'utf8')) as CardFile | null;
        const module = String(doc?.module ?? file.replace(/\.yaml$/, '')).toLowerCase();
        for (const card of doc?.cards ?? []) {
            if (!card.id) {
                continue;
            }
            cards.push({
                id: card.id,
                module,
                feature: card.acceptance?.feature ?? `score/acceptance/${module}.feature`,
                scenarios: card.acceptance?.scenarios ?? []
            });
        }
    }
    return cards;
}

/** Reads the scenario names and the tags written above each one. Tags above Feature belong to the file. */
function parseFeature(text: string): Scenario[] {
    const scenarios: Scenario[] = [];
    let pending: string[] = [];
    const lines = text.split(/\r?\n/);
    lines.forEach((raw, index) => {
        const line = raw.trim();
        if (line.startsWith('#') || line.length === 0) {
            return;
        }
        if (line.startsWith('@')) {
            pending.push(...line.split(/\s+/).filter((tag) => tag.startsWith('@')));
            return;
        }
        const match = /^(Scenario|Scenario Outline|Example):\s*(.+)$/.exec(line);
        if (match?.[2]) {
            scenarios.push({ name: match[2].trim(), line: index + 1, tags: pending });
        }
        pending = [];
    });
    return scenarios;
}

function main(): number {
    const only = parseArgs(process.argv.slice(2));
    const cards = loadCards();
    const cardIds = new Set(cards.map((card) => card.id));
    const problems: string[] = [];

    const featurePaths = new Set<string>();
    for (const card of cards) {
        if (!only || only.has(card.module)) {
            featurePaths.add(card.feature);
        }
    }
    if (existsSync(ACCEPTANCE_DIR)) {
        for (const name of readdirSync(ACCEPTANCE_DIR)) {
            if (name.endsWith('.feature') && (!only || only.has(name.replace(/\.feature$/, '')))) {
                featurePaths.add(`score/acceptance/${name}`);
            }
        }
    }

    const byFeature = new Map<string, Scenario[]>();
    for (const path of [...featurePaths].sort()) {
        const full = join(ROOT, path);
        if (!existsSync(full)) {
            problems.push(`${path}: the file is missing`);
            byFeature.set(path, []);
            continue;
        }
        const text = readFileSync(full, 'utf8');
        text.split(/\r?\n/).forEach((line, index) => {
            if (WRONG_CONSOLE_LINK.test(line)) {
                problems.push(
                    `${path}:${index + 1}: a Console link must be {{org}}/app/c__PW_Console#/<route>; ` +
                        '/lightning/n/PW_Console and /lightning/app/c__PW_Console do not open the Console'
                );
            }
        });
        const scenarios = parseFeature(text);
        byFeature.set(path, scenarios);
        const seen = new Set<string>();
        for (const scenario of scenarios) {
            const where = `${path}:${scenario.line}`;
            if (seen.has(scenario.name)) {
                problems.push(`${where}: the scenario name "${scenario.name}" is used twice`);
            }
            seen.add(scenario.name);
            const cardTags = scenario.tags.filter((tag) => tag.startsWith('@card:'));
            if (cardTags.length === 0) {
                problems.push(`${where}: "${scenario.name}" has no @card: tag`);
            }
            for (const tag of cardTags) {
                const id = tag.slice('@card:'.length);
                if (!cardIds.has(id)) {
                    problems.push(`${where}: ${tag} names a card that does not exist`);
                }
            }
        }
    }

    for (const card of cards) {
        if (only && !only.has(card.module)) {
            continue;
        }
        const scenarios = byFeature.get(card.feature) ?? [];
        for (const name of card.scenarios) {
            const found = scenarios.find((scenario) => scenario.name === name);
            if (!found) {
                problems.push(`${card.id}: no scenario "${name}" in ${card.feature}`);
            } else if (!found.tags.includes(`@card:${card.id}`)) {
                problems.push(
                    `${card.feature}:${found.line}: "${name}" is named by ${card.id} but not tagged @card:${card.id}`
                );
            }
        }
    }

    const checked = [...byFeature.values()].reduce((sum, list) => sum + list.length, 0);
    if (problems.length > 0) {
        console.error(`Acceptance check failed with ${problems.length} problem(s):`);
        for (const problem of problems) {
            console.error(`  ${problem}`);
        }
        return 1;
    }
    console.log(`Acceptance check passed: ${checked} scenarios in ${byFeature.size} feature file(s).`);
    return 0;
}

process.exitCode = main();
