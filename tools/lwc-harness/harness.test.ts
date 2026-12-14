// Proves the LWC test harness (card PLT-004): jest.config.js runs the axe rules after every
// Lightning web component test, so a field with no label fails a test that passes its own checks.
//
//   node --test tools/lwc-harness/harness.test.ts

import { spawnSync } from 'node:child_process';
import { dirname, join, relative } from 'node:path';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const JEST = join(ROOT, 'node_modules', '.bin', 'jest');

/** Runs one fixture test file with the repository's Jest config. */
function runFixture(name: string) {
    const fixture = relative(ROOT, join(ROOT, 'tools', 'lwc-harness', 'fixtures', name));
    const run = spawnSync(JEST, ['--ci', '--testMatch', `**/${fixture}`], {
        cwd: ROOT,
        encoding: 'utf8',
        env: { ...process.env, FORCE_COLOR: '0' }
    });
    return { status: run.status, output: `${run.stdout}${run.stderr}` };
}

test('a component whose field has a label passes', () => {
    const run = runFixture('labeled.fixture.js');
    assert.equal(run.status, 0, run.output);
    assert.match(run.output, /Tests:\s+1 passed, 1 total/);
});

test('a component whose field has no label fails on the axe label rule', () => {
    const run = runFixture('unlabeled.fixture.js');
    assert.notEqual(run.status, 0, 'the missing label must fail the test');
    assert.match(run.output, /\[label\] Ensure every form element has a label/);
    assert.match(run.output, /Tests:\s+1 failed, 1 total/);
});

test('the default run finds tests only under force-app lwc __tests__ folders', () => {
    const run = spawnSync(JEST, ['--listTests'], { cwd: ROOT, encoding: 'utf8' });
    assert.equal(run.status, 0, run.stderr);
    for (const file of run.stdout.split('\n').filter(Boolean)) {
        assert.match(relative(ROOT, file), /^force-app\/.*\/lwc\/.*\/__tests__\/.*\.test\.[jt]s$/);
    }
});
