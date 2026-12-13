// The rules behind tools/generators/security-todo/index.ts, kept apart so they can be tested.

import ts from 'typescript';

/** A security script held back for a card: `test.todo('[RT-nn] ... @card:<ID>', ...)`. */
export interface TodoScript {
    file: string;
    line: number;
    title: string;
    finding: string | undefined;
    cards: string[];
}

/** What one script file holds: its todo scripts, and anything that skips a test some other way. */
export interface ScanResult {
    todos: TodoScript[];
    problems: string[];
}

const TEST_FUNCTIONS = new Set(['test', 'it', 'describe', 'suite']);
const SKIPPING_OPTIONS = new Set(['skip', 'todo', 'only']);
const CONTEXT_SKIPS = new Set(['skip', 'todo', 'runOnly']);
const FINDING_TAG = /\[(RT-\d{2,})\]/g;
const CARD_TAG = /@card:([A-Z]{3}-\d{3})\b/g;

/**
 * `test`, `it`, `describe`, or `suite`, with any `.skip`/`.only`/`.todo`, or a subtest on a test
 * context (`t.test`, where `t` is a test callback's first parameter).
 */
function testCall(call: ts.CallExpression, contexts: Set<string>): { modifier: string | undefined } | undefined {
    const callee = call.expression;
    if (ts.isIdentifier(callee)) {
        return TEST_FUNCTIONS.has(callee.text) ? { modifier: undefined } : undefined;
    }
    if (!ts.isPropertyAccessExpression(callee) || !ts.isIdentifier(callee.expression)) {
        return undefined;
    }
    const name = callee.name.text;
    if (TEST_FUNCTIONS.has(callee.expression.text)) {
        return { modifier: name };
    }
    return name === 'test' && contexts.has(callee.expression.text) ? { modifier: undefined } : undefined;
}

function isFunction(node: ts.Node): node is ts.ArrowFunction | ts.FunctionExpression {
    return ts.isArrowFunction(node) || ts.isFunctionExpression(node);
}

function isTitle(node: ts.Node): node is ts.StringLiteral | ts.NoSubstitutionTemplateLiteral {
    return ts.isStringLiteral(node) || ts.isNoSubstitutionTemplateLiteral(node);
}

/** Every `return` in a test's own body; one inside a nested function returns from that function. */
function returnsIn(body: ts.Node): ts.ReturnStatement[] {
    const found: ts.ReturnStatement[] = [];
    const visit = (node: ts.Node): void => {
        if (ts.isReturnStatement(node)) {
            found.push(node);
        }
        if (!ts.isFunctionLike(node)) {
            ts.forEachChild(node, visit);
        }
    };
    ts.forEachChild(body, visit);
    return found;
}

/**
 * Finds the todo scripts in one file, and every other way the file skips a test or part of one,
 * which is never allowed: `.skip` or `.only`, a skip, todo, or only option (whatever its value),
 * options that are not written inline, a `return` in a test's body, and a test context's
 * `skip()`, `todo()`, or `runOnly()`.
 */
export function scanSource(file: string, source: string): ScanResult {
    const result: ScanResult = { todos: [], problems: [] };
    const contexts = new Set<string>();
    const sourceFile = ts.createSourceFile(file, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TS);
    const where = (node: ts.Node): string =>
        `${file}:${sourceFile.getLineAndCharacterOfPosition(node.getStart(sourceFile)).line + 1}`;
    const problem = (node: ts.Node, message: string): void => {
        result.problems.push(`${where(node)}: ${message}`);
    };

    const checkTest = (call: ts.CallExpression, modifier: string | undefined): void => {
        if (modifier === 'skip' || modifier === 'only') {
            problem(call, `test.${modifier} is not allowed; only test.todo for an open finding`);
        }
        let title: string | undefined;
        call.arguments.forEach((argument, index) => {
            if (isFunction(argument)) {
                const context = argument.parameters[0]?.name;
                if (context && ts.isIdentifier(context)) {
                    contexts.add(context.text);
                }
                for (const early of returnsIn(argument.body)) {
                    problem(early, 'a return in a test body skips the rest of the test');
                }
            } else if (ts.isObjectLiteralExpression(argument)) {
                for (const property of argument.properties) {
                    const name = property.name && ts.isIdentifier(property.name) ? property.name.text : undefined;
                    if (ts.isSpreadAssignment(property) || (name !== undefined && SKIPPING_OPTIONS.has(name))) {
                        problem(property, 'a test option may not skip, mark todo, or run only some tests');
                    }
                }
            } else if (index === 0 && isTitle(argument)) {
                title = argument.text;
            } else if (index !== 0 || !ts.isTemplateExpression(argument)) {
                problem(argument, "a test's title and options must be written inline");
            }
        });
        if (modifier === 'todo') {
            if (title === undefined) {
                problem(call, 'a todo test needs a plain string title naming its finding and card');
                return;
            }
            const findings = [...title.matchAll(FINDING_TAG)].map((tag) => tag[1]);
            result.todos.push({
                file,
                line: sourceFile.getLineAndCharacterOfPosition(call.getStart(sourceFile)).line + 1,
                title,
                finding: findings.length === 1 ? findings[0] : undefined,
                cards: [...title.matchAll(CARD_TAG)].map((tag) => tag[1])
            });
        }
    };

    const visit = (node: ts.Node): void => {
        if (ts.isCallExpression(node)) {
            const found = testCall(node, contexts);
            if (found) {
                checkTest(node, found.modifier);
            } else if (ts.isPropertyAccessExpression(node.expression) && CONTEXT_SKIPS.has(node.expression.name.text)) {
                problem(node, `${node.expression.getText(sourceFile)}() skips tests; it is not allowed`);
            }
        }
        ts.forEachChild(node, visit);
    };
    visit(sourceFile);
    return result;
}

/**
 * The findings the red team report lists as Open, from its findings table: each row's text by
 * finding ID. A row is open when its last cell (Status) starts with "Open".
 */
export function openFindings(report: string): Map<string, string> {
    const open = new Map<string, string>();
    for (const line of report.split('\n')) {
        const cells = line
            .split('|')
            .map((cell) => cell.trim())
            .filter((cell) => cell !== '');
        if (cells.length > 2 && /^RT-\d{2,}$/.test(cells[0]) && /^open\b/i.test(cells[cells.length - 1])) {
            open.set(cells[0], line);
        }
    }
    return open;
}

/**
 * Checks each todo script: it names exactly one finding, which the report lists as Open, and
 * exactly one card, which the finding's row names as its owner, which exists, and which is not
 * marked done.
 * @param todos the todo scripts
 * @param statusById each card's status (todo when the card sets none)
 * @param openById the open findings' rows, by finding ID
 */
export function checkTodos(
    todos: TodoScript[],
    statusById: Map<string, string>,
    openById: Map<string, string>
): string[] {
    const problems: string[] = [];
    for (const todo of todos) {
        const where = `${todo.file}:${todo.line}: "${todo.title}"`;
        const card = todo.cards.length === 1 ? todo.cards[0] : undefined;
        const row = todo.finding ? openById.get(todo.finding) : undefined;
        const status = card ? statusById.get(card) : undefined;
        if (!todo.finding || !card) {
            problems.push(`${where} must name one finding, as [RT-nn], and one card, as @card:<ID>`);
        } else if (!row) {
            problems.push(`${where}: ${todo.finding} is not Open in docs/security/m0-red-team.md, so it must pass`);
        } else if (!row.includes(card)) {
            problems.push(`${where}: the report's row for ${todo.finding} does not name ${card} as its owner`);
        } else if (status === undefined) {
            problems.push(`${where}: card ${card} is not in score/tasks`);
        } else if (status === 'done') {
            problems.push(`${where}: ${card} is marked status: done; make this a plain test that passes`);
        }
    }
    return problems;
}

const RUNNER = /\b(?:node|npx|npm|playwright)\b/;
const NARROWING_FLAG =
    /(?:^|[\s"'])(?:--test-name-pattern|--test-skip-pattern|--test-only|--grep-invert|--grep|-g)(?=[=\s"']|$)/;

/**
 * Finds command lines that run the security scripts with only some of them: a name, skip, or grep
 * pattern, or --test-only, on a line that runs tests/security (or sets NODE_OPTIONS).
 */
export function scanCommandLines(file: string, text: string): string[] {
    const problems: string[] = [];
    text.split('\n').forEach((line, index) => {
        const runsSecurity = line.includes('tests/security') && RUNNER.test(line);
        if ((runsSecurity || line.includes('NODE_OPTIONS')) && NARROWING_FLAG.test(line)) {
            problems.push(
                `${file}:${index + 1}: the security scripts must run whole, with no name, skip, or grep pattern`
            );
        }
    });
    return problems;
}
