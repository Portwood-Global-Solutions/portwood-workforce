// Tests for the regression skeleton generator: node --test tools/generators/regression/regression.test.ts
import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
    kindsFor,
    missingSnippet,
    notRunCount,
    parseFeature,
    planSpecs,
    renderSkeleton,
    testTitle,
    testTitles,
    type SpecCard
} from './lib.ts';

const FEATURE = `@module:hrs
Feature: Hours
  Plain words about the module.

  # ----
  # HRS-001
  # ----

  @card:HRS-001 @card:HRS-005 @api @ui @op:Hours.applyRosterActions
  Scenario: Staff check people in
    Given a Shift "Saturday Food Sort" today
      """
      Shift = PW_Shift__c
      """
    When the coordinator sends these roster actions:
      | person   | action  |
      | Ben Cole | CheckIn |
    Then Ben's Assignment has Status "Checked In"

  @card:HRS-001 @api @negative
  Scenario: A lead's call is refused
    Given no session
    When the lead asks
    Then the call is refused with "PW_Error_Not_Authorized"

  @card:HRS-005
  Scenario: Untagged goes to the API spec
    Given nothing
`;

const ROSTER: SpecCard = {
    id: 'HRS-001',
    title: 'Hours service: roster',
    status: 'todo',
    api: 'tests/regression/api/hrs/HRS-001.spec.ts'
};
const APPROVAL: SpecCard = {
    id: 'HRS-005',
    title: 'Approve hours',
    status: 'done',
    api: 'tests/regression/api/hrs/HRS-005.spec.ts',
    ui: 'tests/regression/ui/hrs/HRS-005.spec.ts'
};

test('parseFeature reads names, tags, steps, doc strings, and tables', () => {
    const scenarios = parseFeature(FEATURE, 'score/acceptance/hrs.feature');
    assert.equal(scenarios.length, 3);
    const [first, second] = scenarios;
    assert.equal(first?.name, 'Staff check people in');
    assert.deepEqual(first?.tags, ['@card:HRS-001', '@card:HRS-005', '@api', '@ui', '@op:Hours.applyRosterActions']);
    assert.deepEqual(first?.steps, [
        'Given a Shift "Saturday Food Sort" today',
        '  """',
        '  Shift = PW_Shift__c',
        '  """',
        'When the coordinator sends these roster actions:',
        '  | person   | action  |',
        '  | Ben Cole | CheckIn |',
        'Then Ben\'s Assignment has Status "Checked In"'
    ]);
    assert.equal(first?.line, 10);
    assert.deepEqual(second?.tags, ['@card:HRS-001', '@api', '@negative']);
});

test('kindsFor follows the @api and @ui tags, and gives untagged scenarios the API spec', () => {
    const [both, apiOnly, untagged] = parseFeature(FEATURE, 'hrs.feature');
    assert.ok(both && apiOnly && untagged);
    assert.deepEqual(kindsFor(both, APPROVAL), ['api', 'ui']);
    assert.deepEqual(kindsFor(both, ROSTER), ['api']);
    assert.deepEqual(kindsFor(untagged, APPROVAL), ['api']);
    assert.deepEqual(kindsFor(untagged, { ...APPROVAL, api: undefined }), ['ui']);
});

test('planSpecs gives each card spec its own scenarios', () => {
    const specs = planSpecs([ROSTER, APPROVAL], parseFeature(FEATURE, 'hrs.feature'));
    const names = specs.map((spec) => `${spec.path}: ${spec.scenarios.map((item) => item.name).join(' | ')}`);
    assert.deepEqual(names, [
        "tests/regression/api/hrs/HRS-001.spec.ts: Staff check people in | A lead's call is refused",
        'tests/regression/api/hrs/HRS-005.spec.ts: Staff check people in | Untagged goes to the API spec',
        'tests/regression/ui/hrs/HRS-005.spec.ts: Staff check people in'
    ]);
});

test('a skeleton holds one fixme per scenario, titled with the card tag, and reads back', () => {
    const [spec] = planSpecs([ROSTER], parseFeature(FEATURE, 'score/acceptance/hrs.feature'));
    assert.ok(spec);
    const source = renderSkeleton(spec);
    assert.deepEqual(testTitles(source), [
        'Staff check people in @card:HRS-001',
        "A lead's call is refused @card:HRS-001"
    ]);
    assert.equal(notRunCount(source), 2);
    assert.match(source, /\/\/ Given a Shift "Saturday Food Sort" today/);
    assert.match(source, /\/\/ Tags: @card:HRS-001 @card:HRS-005 @api @ui @op:Hours\.applyRosterActions/);
    assert.match(source, /score\/acceptance\/hrs\.feature/);
    assert.doesNotMatch(source, /import \{[^}]*expect/);
    assert.match(source, /test\.fixme\('Staff check people in @card:HRS-001', \{ tag: '@api' \}, async/);
});

test('testTitles reads every quote style and ignores describe and step', () => {
    const source = [
        "test.describe('HRS-001 Hours', () => {",
        "    test('One @card:HRS-001', async () => {",
        "        await test.step('not a test', async () => {});",
        '    });',
        '    test.fixme("Two \\"quoted\\" @card:HRS-001", async () => {});',
        '    test(`Three @card:HRS-001`, async () => {});',
        '    test.skip(',
        "        'Four @card:HRS-001',",
        '        async () => {}',
        '    );',
        '});'
    ].join('\n');
    assert.deepEqual(testTitles(source), [
        'One @card:HRS-001',
        'Two "quoted" @card:HRS-001',
        'Three @card:HRS-001',
        'Four @card:HRS-001'
    ]);
    assert.equal(notRunCount(source), 2);
});

test('the missing-test snippet carries the exact title', () => {
    const [scenario] = parseFeature(FEATURE, 'hrs.feature');
    assert.ok(scenario);
    const snippet = missingSnippet(scenario, 'HRS-005', 'ui');
    assert.deepEqual(testTitles(snippet), [testTitle(scenario, 'HRS-005')]);
});
