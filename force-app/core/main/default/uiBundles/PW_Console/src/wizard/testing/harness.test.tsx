import { describe, expect, it } from 'vitest';
import { renderWithProviders } from '@/test/render';
import { createMockWizardAdapters } from '../adapters';
import { Wizard } from '../Wizard';
import type { WizardDefinition } from '../types';
import { expectBlueButtonReachesPublish } from './blueButton';
import { expectKeyboardOnlyReachesPublish } from './keyboardOnly';

const definition: WizardDefinition = {
  id: 'harness-check',
  titleKey: 'common.demo.shift.title',
  steps: [
    {
      id: 'name',
      nameKey: 'common.demo.shift.program.name',
      questionKey: 'common.demo.shift.program.question',
      hintKey: 'common.demo.shift.program.hint',
      helpSlug: 'x',
      fields: [{ kind: 'text', name: 'name', label: 'Name', required: true }],
    },
    {
      id: 'choice',
      nameKey: 'common.demo.shift.repeat.name',
      questionKey: 'common.demo.shift.repeat.question',
      hintKey: 'common.demo.shift.repeat.hint',
      helpSlug: 'x',
      fields: [
        {
          kind: 'radioCards',
          name: 'repeat',
          label: 'Repeat',
          required: true,
          options: [
            { value: 'weekly', label: 'Weekly' },
            { value: 'once', label: 'Once' },
          ],
        },
        {
          kind: 'select',
          name: 'size',
          label: 'Size',
          required: true,
          options: [
            { value: 's', label: 'Small' },
            { value: 'l', label: 'Large' },
          ],
        },
        { kind: 'checkbox', name: 'ok', label: 'I agree', required: true },
      ],
    },
  ],
  review: { helpSlug: 'x', sentences: () => [] },
  publish: async () => ({ message: { text: 'Done.' } }),
};

const render = () =>
  renderWithProviders(
    <Wizard definition={definition} adapters={createMockWizardAdapters()} />
  );

const answers = {
  name: { name: 'Ana' },
  choice: { repeat: 'once', size: 'l', ok: true },
};

describe('wizard test harnesses', () => {
  it('fill every kind of field and reach Publish', async () => {
    expect(
      (await expectBlueButtonReachesPublish({ render, answers })).visited
    ).toEqual(['name', 'choice', 'review']);
  });

  it('do the same with the keyboard only', async () => {
    expect(
      (await expectKeyboardOnlyReachesPublish({ render, answers })).visited
    ).toEqual(['name', 'choice', 'review']);
  });

  it('fail with the problem shown when a required answer is missing', async () => {
    await expect(
      expectBlueButtonReachesPublish({
        render,
        answers: { name: { name: 'Ana' } },
      })
    ).rejects.toThrow(
      /The blue button did not leave step "choice": .*fix 3 things/
    );
  });

  it('fail when an answer names a field the step does not have', async () => {
    await expect(
      expectBlueButtonReachesPublish({
        render,
        answers: { name: { nope: 'x' } },
      })
    ).rejects.toThrow(/No field named "nope"/);
  });

  it('fail when a step never comes', async () => {
    await expect(
      expectBlueButtonReachesPublish({
        render,
        answers: { ...answers, ghost: { a: 'b' } },
      })
    ).rejects.toThrow(/never showed/);
  });

  it('fail when Tab cannot reach a field', async () => {
    await expect(
      expectKeyboardOnlyReachesPublish({ render, answers, maxTabs: 1 })
    ).rejects.toThrow(/Tab never reached/);
  });
});
