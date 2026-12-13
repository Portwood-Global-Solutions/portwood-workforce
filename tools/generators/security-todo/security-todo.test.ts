// Tests for the security script check: node --test tools/generators/security-todo/security-todo.test.ts
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { checkCards, scanSource } from './lib.ts';

test('a todo test tagged with a card is allowed', () => {
    const scanned = scanSource('a.test.ts', "test.todo('[RT-06] limits logins @card:POR-001', async () => {});");
    assert.deepEqual(scanned.problems, []);
    assert.deepEqual(scanned.todos, [
        { file: 'a.test.ts', title: '[RT-06] limits logins @card:POR-001', cards: ['POR-001'] }
    ]);
});

test('a todo test without a card, and every other kind of skip, is refused', () => {
    const source = [
        "test.todo('no card here', () => {});",
        'test.todo(title, () => {});',
        "test.skip('skipped', () => {});",
        "test.only('only', () => {});",
        "test('option', { skip: true }, () => {});",
        "test('reason', { todo: 'later' }, () => {});",
        "test('self', (t) => { t.skip('no'); });"
    ].join('\n');
    const scanned = scanSource('b.test.ts', source);
    assert.equal(scanned.todos.length, 0);
    assert.equal(scanned.problems.length, 7, scanned.problems.join('\n'));
    assert.match(scanned.problems[0], /b\.test\.ts:1: .*names no card/);
});

test('plain tests and words like skipped are not flagged', () => {
    const scanned = scanSource('c.test.ts', "test('nothing is skipped', async () => { const todoList = []; });");
    assert.deepEqual(scanned, { todos: [], problems: [] });
});

test('a card marked done with a todo test left fails, as does an unknown card', () => {
    const todos = [
        { file: 'a.test.ts', title: 'one @card:POR-001', cards: ['POR-001'] },
        { file: 'a.test.ts', title: 'two @card:XYZ-999', cards: ['XYZ-999'] }
    ];
    assert.deepEqual(checkCards(todos.slice(0, 1), new Map([['POR-001', 'todo']])), []);
    const problems = checkCards(todos, new Map([['POR-001', 'done']]));
    assert.equal(problems.length, 2);
    assert.match(problems[0], /POR-001 is marked status: done/);
    assert.match(problems[1], /XYZ-999, which is not in score\/tasks/);
});
