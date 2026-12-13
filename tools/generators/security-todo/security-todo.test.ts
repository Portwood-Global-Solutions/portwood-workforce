// Tests for the security script check: node --test tools/generators/security-todo/security-todo.test.ts
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { checkTodos, openFindings, scanCommandLines, scanSource } from './lib.ts';

const REPORT = [
    '| ID | Severity | Type | Title | Where | Proven | Status |',
    '| --- | --- | --- | --- | --- | --- | --- |',
    '| RT-06 | Medium | Takeover | Login | spike | Live | Open: its scripts are test.todo for card POR-001 |',
    '| RT-07 | Medium | Abuse | Flood | x | Live | Fixed, verified |',
    '| RT-13 | Low | Enumeration | Timing | x | Live | Open |'
].join('\n');
const OPEN = openFindings(REPORT);
const STATUSES = new Map([
    ['POR-001', 'todo'],
    ['ASG-001', 'todo']
]);

test('a todo test for an open finding, tagged with the card its row names, is allowed', () => {
    const scanned = scanSource('a.test.ts', "test.todo('[RT-06] limits logins @card:POR-001', async () => {});");
    assert.deepEqual(scanned.problems, []);
    assert.equal(scanned.todos.length, 1);
    assert.equal(scanned.todos[0].finding, 'RT-06');
    assert.deepEqual(checkTodos(scanned.todos, STATUSES, OPEN), []);
});

test('the report table gives only the open findings', () => {
    assert.deepEqual([...OPEN.keys()], ['RT-06', 'RT-13']);
});

test('a todo test for a fixed finding, an unmapped card, no finding, or a done card is refused', () => {
    const titles = [
        '[RT-07] fixed finding @card:POR-001',
        '[RT-13] open but its row names no card @card:POR-001',
        '[RT-06] wrong card @card:ASG-001',
        'no finding @card:POR-001',
        '[RT-06] no card'
    ];
    const todos = titles.flatMap((title) => scanSource('b.test.ts', `test.todo('${title}', () => {});`).todos);
    const problems = checkTodos(todos, STATUSES, OPEN);
    assert.equal(problems.length, titles.length, problems.join('\n'));
    assert.match(problems[0], /RT-07 is not Open/);
    assert.match(problems[1], /does not name POR-001/);
    assert.match(problems[2], /does not name ASG-001/);
    const held = scanSource('c.test.ts', "test.todo('[RT-06] x @card:POR-001', () => {});").todos;
    const done = checkTodos(held, new Map([['POR-001', 'done']]), OPEN);
    assert.match(done[0], /POR-001 is marked status: done/);
});

test('every other way to skip a test, or part of one, is refused', () => {
    const cases = [
        "test.skip('skipped', () => {});",
        "test.only('only', () => {});",
        "describe.skip('group', () => {});",
        "test('literal option', { skip: true }, () => {});",
        "test('variable option', { skip: !process.env.PW_SITE_URL }, () => {});",
        "test('shorthand option', { todo }, () => {});",
        "test('spread options', { ...options }, () => {});",
        "test('options from a variable', options, () => {});",
        "test('early return', async () => { if (!process.env.X) { return; } assert.ok(false); });",
        "test('self skip', (t) => { t.skip('no'); });",
        "test('run only', (t) => { t.runOnly(true); });",
        "test('subtest', async (t) => { await t.test('inner', { skip: true }, () => {}); });",
        'test(title, () => {});'
    ];
    for (const source of cases) {
        assert.ok(scanSource('d.test.ts', source).problems.length > 0, `not caught: ${source}`);
    }
});

test('plain tests, template titles, regex .test(), and returns in nested functions are fine', () => {
    const source = [
        "test('plain', async () => { const ok = /x/.test('x'); assert.ok(ok); });",
        'test(`[guard] ${name}`, () => { const pick = (n) => { return n * 2; }; assert.equal(pick(1), 2); });',
        "test('arrow body', () => assert.ok(true));",
        'const helper = () => { return 1; };'
    ].join('\n');
    assert.deepEqual(scanSource('e.test.ts', source), { todos: [], problems: [] });
});

test('a command line that narrows the security run is refused', () => {
    const text = [
        'node --test --test-concurrency=1 tests/security/api/',
        'node --test --test-name-pattern="RT-0" tests/security/api/',
        'node --test --test-skip-pattern=RT-03 tests/security/api/',
        '"security": "node --test --test-only tests/security/api/"',
        'npx playwright test tests/security --grep-invert RT',
        'NODE_OPTIONS="--test-skip-pattern=RT" npm run security',
        'Grep patterns are not allowed here (prose about tests/security).'
    ].join('\n');
    const problems = scanCommandLines('f.md', text);
    assert.deepEqual(
        problems.map((problem) => Number(problem.split(':')[1])),
        [2, 3, 4, 5, 6]
    );
});
