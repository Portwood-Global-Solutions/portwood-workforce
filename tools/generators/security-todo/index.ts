#!/usr/bin/env node
// Checks the live security scripts in tests/security/api. Writes nothing; --check is accepted so
// tools/run-generators.ts runs it with every generator (npm run generate:check in CI).
//
//   node tools/generators/security-todo/index.ts [--check]
//
// A security script may be held back only as `test.todo(...)` whose title names the card that
// will make it pass, as `@card:<ID>` (the same tag the regression skeletons use). This fails when:
//   - a script is skipped any other way (test.skip, test.only, a skip or todo option, t.skip()),
//   - a todo script names no card, or a card that is not in score/tasks,
//   - a card is marked `status: done` while a script that names it is still todo.
// See tests/security/README.md.

import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parse } from 'yaml';
import { checkCards, scanSource, type TodoScript } from './lib.ts';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const SCRIPT_DIR = 'tests/security/api';
const TASK_DIR = 'score/tasks';

function asRecord(value: unknown): Record<string, unknown> {
    return value !== null && typeof value === 'object' ? (value as Record<string, unknown>) : {};
}

/** Each card's status from score/tasks/*.yaml; a card that sets none is todo. */
function cardStatuses(): Map<string, string> {
    const statuses = new Map<string, string>();
    const dir = join(ROOT, TASK_DIR);
    if (!existsSync(dir)) {
        return statuses;
    }
    for (const name of readdirSync(dir).filter((file) => file.endsWith('.yaml'))) {
        const doc: unknown = parse(readFileSync(join(dir, name), 'utf8'));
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
    const dir = join(ROOT, SCRIPT_DIR);
    const files = existsSync(dir)
        ? readdirSync(dir, { recursive: true, encoding: 'utf8' })
              .filter((file) => file.endsWith('.ts'))
              .sort()
        : [];
    const todos: TodoScript[] = [];
    const problems: string[] = [];
    for (const file of files) {
        const scanned = scanSource(`${SCRIPT_DIR}/${file}`, readFileSync(join(dir, file), 'utf8'));
        todos.push(...scanned.todos);
        problems.push(...scanned.problems);
    }
    problems.push(...checkCards(todos, cardStatuses()));
    if (problems.length > 0) {
        process.stderr.write(
            `Security scripts: ${problems.length} problem(s):\n${problems.map((p) => `  ${p}`).join('\n')}\n`
        );
        return 1;
    }
    const cards = [...new Set(todos.flatMap((todo) => todo.cards))].sort();
    process.stdout.write(
        `Security scripts: ${files.length} file(s), ${todos.length} todo test(s)` +
            (cards.length > 0 ? ` waiting on ${cards.join(', ')}` : '') +
            '; nothing else skipped.\n'
    );
    return 0;
}

process.exitCode = main();
