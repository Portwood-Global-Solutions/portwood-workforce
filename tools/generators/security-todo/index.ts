#!/usr/bin/env node
// Checks the live security scripts in tests/security/api. Writes nothing; --check is accepted so
// tools/run-generators.ts runs it with every generator (npm run generate:check in CI).
//
//   node tools/generators/security-todo/index.ts [--check]
//
// A security script may be held back only as `test.todo('[RT-nn] ... @card:<ID>', ...)`, for a
// finding that docs/security/m0-red-team.md lists as Open, whose row there names that card as its
// owner. This fails when:
//   - a todo script names no finding or card, a finding that is not Open, or a card its finding's
//     row does not name, or that is not in score/tasks, or that is marked `status: done`;
//   - a script or part of one is skipped any other way: test.skip or test.only, a skip, todo, or
//     only option (whatever its value) or options not written inline, a `return` in a test's
//     body, or t.skip(), t.todo(), or t.runOnly();
//   - a command line that runs tests/security (package.json, CI workflows, scripts, the security
//     docs) narrows the run with a name, skip, or grep pattern or --test-only.
// See tests/security/README.md.

import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parse } from 'yaml';
import { checkTodos, openFindings, scanCommandLines, scanSource, type TodoScript } from './lib.ts';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const SCRIPT_DIR = 'tests/security/api';
const TASK_DIR = 'score/tasks';
const REPORT = 'docs/security/m0-red-team.md';
const COMMAND_PLACES: { dir: string; pattern: RegExp }[] = [
    { dir: '.', pattern: /^package\.json$/ },
    { dir: '.github/workflows', pattern: /\.ya?ml$/ },
    { dir: 'scripts', pattern: /\.(?:ts|js|mjs|sh)$/ },
    { dir: 'tests/security', pattern: /\.md$/ },
    { dir: 'docs/security', pattern: /\.md$/ }
];

function asRecord(value: unknown): Record<string, unknown> {
    return value !== null && typeof value === 'object' ? (value as Record<string, unknown>) : {};
}

function filesIn(dir: string, pattern: RegExp, recursive: boolean): string[] {
    const full = join(ROOT, dir);
    if (!existsSync(full)) {
        return [];
    }
    return readdirSync(full, { recursive, encoding: 'utf8' })
        .filter((file) => pattern.test(file.split('/').pop() ?? file))
        .sort()
        .map((file) => (dir === '.' ? file : `${dir}/${file}`));
}

/** Each card's status from score/tasks/*.yaml; a card that sets none is todo. */
function cardStatuses(): Map<string, string> {
    const statuses = new Map<string, string>();
    for (const file of filesIn(TASK_DIR, /\.yaml$/, false)) {
        const doc: unknown = parse(readFileSync(join(ROOT, file), 'utf8'));
        const body = asRecord(doc);
        let cards: unknown[] = [doc];
        if (Array.isArray(doc)) {
            cards = doc;
        } else if (Array.isArray(body.cards)) {
            cards = body.cards;
        }
        for (const card of cards.map(asRecord)) {
            if (typeof card.id === 'string') {
                statuses.set(card.id, typeof card.status === 'string' && card.status ? card.status : 'todo');
            }
        }
    }
    return statuses;
}

function main(): number {
    const scripts = filesIn(SCRIPT_DIR, /\.ts$/, true);
    const todos: TodoScript[] = [];
    const problems: string[] = [];
    for (const file of scripts) {
        const scanned = scanSource(file, readFileSync(join(ROOT, file), 'utf8'));
        todos.push(...scanned.todos);
        problems.push(...scanned.problems);
    }
    const report = existsSync(join(ROOT, REPORT)) ? readFileSync(join(ROOT, REPORT), 'utf8') : '';
    problems.push(...checkTodos(todos, cardStatuses(), openFindings(report)));
    for (const place of COMMAND_PLACES) {
        for (const file of filesIn(place.dir, place.pattern, place.dir !== '.')) {
            problems.push(...scanCommandLines(file, readFileSync(join(ROOT, file), 'utf8')));
        }
    }
    if (problems.length > 0) {
        process.stderr.write(
            `Security scripts: ${problems.length} problem(s):\n${problems.map((p) => `  ${p}`).join('\n')}\n`
        );
        return 1;
    }
    const held = todos.map((todo) => `${todo.finding} for ${todo.cards[0]}`);
    process.stdout.write(
        `Security scripts: ${scripts.length} file(s), ${todos.length} todo test(s)` +
            (held.length > 0 ? ` (${[...new Set(held)].join(', ')})` : '') +
            '; nothing else skipped.\n'
    );
    return 0;
}

process.exitCode = main();
