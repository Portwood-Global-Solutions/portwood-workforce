import { describe, expect, it } from 'vitest';
import { createTranslator } from '@/i18n';
import {
  applyDefaults,
  buildSteps,
  checkField,
  CUSTOM_FIELDS_STEP_ID,
  customFieldSentences,
  describeAnswer,
  isEmptyAnswer,
  isRequired,
  parseNumber,
  pruneInvalidChoices,
  resolveOptions,
  validateStep,
  visibleSteps,
} from './engine';
import type { Answers, FieldSpec, WizardDefinition, WizardStep } from './types';

const i18n = createTranslator('en', { strict: true });

function step(
  id: string,
  fields: FieldSpec[] = [],
  extra: Partial<WizardStep> = {}
): WizardStep {
  return {
    id,
    nameKey: 'common.demo.shift.program.name',
    questionKey: 'common.demo.shift.program.question',
    hintKey: 'common.demo.shift.program.hint',
    helpSlug: 'help',
    fields,
    ...extra,
  };
}

function definition(steps: WizardStep[], withCustom = true): WizardDefinition {
  return {
    id: 'test',
    titleKey: 'common.demo.shift.title',
    steps,
    customFields: withCustom
      ? { objectApiName: 'PW_Shift__c', helpSlug: 'help' }
      : undefined,
    review: { helpSlug: 'help', sentences: () => [] },
    publish: async () => ({ message: { text: 'ok' } }),
  };
}

const text: FieldSpec = {
  kind: 'text',
  name: 'name',
  label: 'Name',
  required: true,
  maxLength: 5,
};
const count: FieldSpec = {
  kind: 'number',
  name: 'count',
  label: 'Count',
  required: true,
  min: 1,
  max: 10,
};
const pick: FieldSpec = {
  kind: 'select',
  name: 'pick',
  label: 'Pick',
  required: true,
  options: [
    { value: 'a', label: 'Apple' },
    { value: 'b', labelKey: 'common.wizard.review.yes' },
  ],
};

describe('buildSteps', () => {
  it('adds a "More details" step for the org required fields', () => {
    const steps = buildSteps(definition([step('one')]), [text]);
    expect(steps.map(s => s.id)).toEqual(['one', CUSTOM_FIELDS_STEP_ID]);
    expect(steps[1]?.fields).toEqual([text]);
  });

  it('adds nothing when the org has no required fields or the wizard does not ask', () => {
    expect(buildSteps(definition([step('one')]), []).map(s => s.id)).toEqual([
      'one',
    ]);
    expect(
      buildSteps(definition([step('one')], false), [text]).map(s => s.id)
    ).toEqual(['one']);
  });

  it('refuses repeated or reserved step ids', () => {
    expect(() =>
      buildSteps(definition([step('one'), step('one')]), [])
    ).toThrow(/used twice or reserved/);
    expect(() => buildSteps(definition([step('review')]), [])).toThrow(
      /reserved/
    );
  });
});

describe('answers', () => {
  it('skips steps by rule', () => {
    const steps = [step('a'), step('b', [], { skip: a => a.mode === 'quick' })];
    expect(visibleSteps(steps, { mode: 'quick' }).map(s => s.id)).toEqual([
      'a',
    ]);
    expect(visibleSteps(steps, {}).map(s => s.id)).toEqual(['a', 'b']);
  });

  it('knows an empty answer', () => {
    expect(isEmptyAnswer(undefined)).toBe(true);
    expect(isEmptyAnswer('  ')).toBe(true);
    expect(isEmptyAnswer(false)).toBe(true);
    expect(isEmptyAnswer([])).toBe(true);
    expect(isEmptyAnswer('x')).toBe(false);
    expect(isEmptyAnswer(true)).toBe(false);
  });

  it('reads numbers people type', () => {
    expect(parseNumber(' 12 ')).toBe(12);
    expect(parseNumber('1 200')).toBe(1200);
    expect(parseNumber('2.5')).toBeNull();
    expect(parseNumber('2,5', true)).toBe(2.5);
    expect(parseNumber('ten')).toBeNull();
  });

  it('fills defaults only where nobody answered', () => {
    const answers: Answers = { a: 'kept', b: undefined };
    expect(applyDefaults(answers, { a: 'x', b: 'y', c: undefined })).toEqual({
      a: 'kept',
      b: 'y',
    });
  });

  it('resolves choices from lists and from earlier answers', async () => {
    const fromAnswers: FieldSpec = {
      kind: 'radioCards',
      name: 'role',
      label: 'Role',
      options: async (answers: Answers) => [
        { value: `${String(answers.program)}-1`, label: 'One' },
      ],
    };
    const options = await resolveOptions(
      [text, pick, fromAnswers],
      { program: 'p' },
      i18n
    );
    expect(Object.keys(options)).toEqual(['pick', 'role']);
    expect(options.role).toEqual([{ value: 'p-1', label: 'One' }]);
  });

  it('clears a choice that is no longer offered', () => {
    const options = { pick: [{ value: 'a', label: 'A' }] };
    expect(pruneInvalidChoices([pick], { pick: 'z' }, options)).toEqual({
      pick: undefined,
    });
    expect(pruneInvalidChoices([pick], { pick: 'a' }, options)).toEqual({
      pick: 'a',
    });
  });
});

describe('checks', () => {
  it('checks required, numbers, length, and choices', () => {
    expect(checkField(text, '', undefined)).toEqual({
      field: 'name',
      key: 'common.error.required',
    });
    expect(checkField(pick, undefined, undefined)).toEqual({
      field: 'pick',
      key: 'common.error.pickOne',
    });
    expect(checkField({ ...text, required: false }, '', undefined)).toBeNull();
    expect(checkField(text, 'too long', undefined)).toEqual({
      field: 'name',
      key: 'common.error.tooLong',
      params: { max: 5 },
    });
    expect(checkField(count, 'x', undefined)).toEqual({
      field: 'count',
      key: 'common.error.number',
    });
    expect(checkField(count, '0', undefined)).toEqual({
      field: 'count',
      key: 'common.error.numberMin',
      params: { min: 1 },
    });
    expect(checkField(count, '11', undefined)).toEqual({
      field: 'count',
      key: 'common.error.numberMax',
      params: { max: 10 },
    });
    expect(checkField(count, '3', undefined)).toBeNull();
    const whenNew = { ...text, required: (a: Answers) => !a.saved };
    expect(checkField(whenNew, '', undefined, {})).toEqual({
      field: 'name',
      key: 'common.error.required',
    });
    expect(checkField(whenNew, '', undefined, { saved: 'yes' })).toBeNull();
    expect(isRequired(whenNew, {})).toBe(true);
    expect(isRequired(whenNew, { saved: 'yes' })).toBe(false);
    expect(isRequired({ ...text, required: undefined }, {})).toBe(false);
    expect(checkField(pick, 'z', [{ value: 'a', label: 'A' }])).toEqual({
      field: 'pick',
      key: 'common.error.pickOne',
    });
  });

  it("runs the step's own rules only when the basic checks pass", () => {
    const rule = step('s', [text, count], {
      validate: () => [
        { field: 'count', key: 'common.error.generic' },
        { key: 'common.error.generic' },
      ],
    });
    expect(validateStep(rule, {}, {}, i18n).map(i => i.field)).toEqual([
      'name',
      'count',
    ]);
    expect(validateStep(rule, { name: 'Ann', count: '2' }, {}, i18n)).toEqual([
      { field: 'count', key: 'common.error.generic' },
      { key: 'common.error.generic' },
    ]);
  });
});

describe('review words', () => {
  it('describes answers in words', () => {
    const file = new File(['x'], 'roster.csv');
    expect(describeAnswer(text, undefined, i18n)).toBe('');
    expect(describeAnswer(text, true, i18n)).toBe('Yes');
    expect(describeAnswer(text, false, i18n)).toBe('No');
    expect(describeAnswer(text, [file], i18n)).toBe('roster.csv');
    expect(
      describeAnswer(
        { kind: 'date', name: 'd', label: 'D' },
        '2027-01-09',
        i18n
      )
    ).toBe('January 9, 2027');
    expect(
      describeAnswer({ kind: 'time', name: 't', label: 'T' }, '13:30', i18n)
    ).toMatch(/^1:30\sPM$/);
    expect(
      describeAnswer(pick, 'a', i18n, [{ value: 'a', label: 'Apple' }])
    ).toBe('Apple');
    expect(
      describeAnswer(pick, 'b', i18n, [
        { value: 'b', labelKey: 'common.wizard.review.yes' },
      ])
    ).toBe('Yes');
    expect(describeAnswer(text, 'plain', i18n)).toBe('plain');
  });

  it('reads back the org fields that have answers', () => {
    const steps = buildSteps(definition([step('one')]), [
      text,
      {
        ...count,
        required: false,
        labelKey: 'common.demo.shift.people.field',
        label: undefined,
      },
    ]);
    expect(customFieldSentences(steps, { name: 'Ann' }, i18n)).toEqual([
      {
        key: 'common.wizard.review.extra',
        params: { label: 'Name', value: 'Ann' },
        stepId: CUSTOM_FIELDS_STEP_ID,
      },
    ]);
    expect(customFieldSentences([step('one')], { name: 'Ann' }, i18n)).toEqual(
      []
    );
  });
});
