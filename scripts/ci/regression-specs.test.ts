// Tests for picking regression specs: node --test scripts/ci/regression-specs.test.ts
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { SpecError, chooseSpecs, type SpecCard } from './regression-specs.ts';

const CARDS: SpecCard[] = [
    { id: 'ASG-001', test_plan: { regression: { api: 'api/ASG-001.spec.ts', ui: 'ui/ASG-001.spec.ts' } } },
    { id: 'ASG-002', test_plan: { regression: { api: 'api/ASG-002.spec.ts' } } },
    { id: 'ASG-010', test_plan: { regression: {} } }
];
const ON_DISK = new Set(['api/ASG-001.spec.ts', 'ui/ASG-001.spec.ts', 'api/ASG-002.spec.ts']);
const exists = (path: string): boolean => ON_DISK.has(path);

test('every card: the named specs run, and a card that names none is skipped', () => {
    assert.deepEqual(chooseSpecs(CARDS, [], exists), {
        files: ['api/ASG-001.spec.ts', 'ui/ASG-001.spec.ts', 'api/ASG-002.spec.ts'],
        skipped: ['ASG-010']
    });
});

test('chosen cards: only their specs', () => {
    assert.deepEqual(chooseSpecs(CARDS, ['ASG-002', 'ASG-010'], exists), {
        files: ['api/ASG-002.spec.ts'],
        skipped: ['ASG-010']
    });
});

test('a catch-up card alone gives nothing to run', () => {
    assert.deepEqual(chooseSpecs(CARDS, ['ASG-010'], exists), { files: [], skipped: ['ASG-010'] });
});

test('a named spec that is not on disk is an error', () => {
    assert.throws(
        () => chooseSpecs(CARDS, [], (path) => path !== 'ui/ASG-001.spec.ts'),
        (error: unknown) => error instanceof SpecError && /ASG-001 has no regression scripts yet/.test(error.message)
    );
});

test('a card not in the score is an error', () => {
    assert.throws(() => chooseSpecs(CARDS, ['NOPE-001'], exists), SpecError);
});
