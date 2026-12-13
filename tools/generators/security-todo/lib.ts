// The rules behind tools/generators/security-todo/index.ts, kept apart so they can be tested.

/** A security script that is written but waits for a card: `test.todo('... @card:<ID>', ...)`. */
export interface TodoScript {
    file: string;
    title: string;
    cards: string[];
}

/** What one script file holds: its todo scripts, and anything that skips a test some other way. */
export interface ScanResult {
    todos: TodoScript[];
    problems: string[];
}

const TODO_CALL =
    /\b(?:test|it|describe|suite)\.todo\s*\(\s*(?:'((?:[^'\\\n]|\\.)*)'|"((?:[^"\\\n]|\\.)*)"|`((?:[^`\\$]|\\.)*)`)?/g;
const NOT_ALLOWED: { pattern: RegExp; what: string }[] = [
    { pattern: /\b(?:test|it|describe|suite)\.(?:skip|only)\s*\(/g, what: 'test.skip or test.only' },
    { pattern: /\b(?:skip|todo|only)\s*:\s*(?:true|['"`])/g, what: 'a skip, todo, or only option' },
    { pattern: /\b(?:t|ctx|context)\.(?:skip|todo)\s*\(/g, what: 'a test that skips itself' }
];
const CARD_TAG = /@card:([A-Z]{3}-\d{3})\b/g;

function lineOf(source: string, index: number): number {
    return source.slice(0, index).split('\n').length;
}

/**
 * Finds the todo scripts in one file, and every other way the file skips a test, which is never
 * allowed. A todo script must name at least one card with `@card:<ID>` in its title.
 */
export function scanSource(file: string, source: string): ScanResult {
    const result: ScanResult = { todos: [], problems: [] };
    for (const match of source.matchAll(TODO_CALL)) {
        const title = match[1] ?? match[2] ?? match[3];
        const where = `${file}:${lineOf(source, match.index)}`;
        if (title === undefined) {
            result.problems.push(`${where}: a todo test needs a plain string title with @card:<ID>`);
            continue;
        }
        const cards = [...title.matchAll(CARD_TAG)].map((tag) => tag[1]);
        if (cards.length === 0) {
            result.problems.push(`${where}: todo test "${title}" names no card (add @card:<ID>)`);
            continue;
        }
        result.todos.push({ file, title, cards });
    }
    for (const rule of NOT_ALLOWED) {
        for (const match of source.matchAll(rule.pattern)) {
            result.problems.push(
                `${file}:${lineOf(source, match.index)}: ${rule.what} is not allowed; only test.todo tagged @card:<ID>`
            );
        }
    }
    return result;
}

/**
 * Checks each todo script against its cards: the card must exist and must not be marked done.
 * @param todos the todo scripts
 * @param statusById each card's status (todo when the card sets none)
 */
export function checkCards(todos: TodoScript[], statusById: Map<string, string>): string[] {
    const problems: string[] = [];
    for (const todo of todos) {
        for (const card of todo.cards) {
            const status = statusById.get(card);
            if (status === undefined) {
                problems.push(`${todo.file}: "${todo.title}" names card ${card}, which is not in score/tasks`);
            } else if (status === 'done') {
                problems.push(
                    `${todo.file}: ${card} is marked status: done but "${todo.title}" is still todo; make it a plain test that passes`
                );
            }
        }
    }
    return problems;
}
